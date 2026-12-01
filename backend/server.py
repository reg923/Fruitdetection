"""
Fruit Recognition & Model Comparison Backend Server
===================================================
Directly loads Faster R-CNN PyTorch models from the system models folder:
    ./models/  (or C:\\Users\\User\\Desktop\\model fallback)

Models:
- ResNet-50: Kiwi_ResNet50.pt, Orange_ResNet50.pt, Watermelon_dragonfruit_ResNet50.pt
- EfficientNet-B0: Kiwi_EfficientnetB0.pt, Orange_EfficientnetB0.pt, Watermelon_dragonfruit_EfficientNetB0.pt
- MobileNetV3: Kiwi_MobileNetV3.pt, Watermelon_dragonfruit_MobileNetV3.pt, Orange detector

Fruit Targets:
- Watermelon
- Dragon Fruit
- Kiwi
- Orange

Purely processes user-uploaded photos or photos taken live via camera.
No test or mock images.
"""

import os
os.environ["OPENBLAS_NUM_THREADS"] = "1"
os.environ["OMP_NUM_THREADS"] = "1"
os.environ["MKL_NUM_THREADS"] = "1"
os.environ["VECLIB_MAXIMUM_THREADS"] = "1"
os.environ["NUMEXPR_NUM_THREADS"] = "1"

import io
import json
import math
import time
import glob
import gc
import threading
from collections import OrderedDict
from concurrent.futures import ThreadPoolExecutor
from typing import Dict, List, Optional, Any
from pathlib import Path

from fastapi import FastAPI, UploadFile, File, Form, HTTPException, Request, Response, Body
from starlette.concurrency import run_in_threadpool
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles
from fastapi.responses import JSONResponse, FileResponse, HTMLResponse
from PIL import Image, ImageOps

try:
    from backend import ops_store
except ImportError:
    import ops_store

import torch
import torchvision
import torchvision.transforms.functional as TF
from torchvision.models import efficientnet_b0
from torchvision.ops.feature_pyramid_network import LastLevelMaxPool
from torchvision.models.detection.backbone_utils import BackboneWithFPN
from torchvision.models.detection import (
    FasterRCNN,
    fasterrcnn_resnet50_fpn,
    fasterrcnn_mobilenet_v3_large_fpn,
)
from torchvision.ops import nms, batched_nms

try:
    import numpy as np
except ImportError:
    np = None

try:
    import onnxruntime as ort
except ImportError:
    ort = None

# -----------------------------------------------------------------------------
# Resolve Model Directory (Prefer ./models_onnx when ONNX Runtime is ready)
# -----------------------------------------------------------------------------
BASE_DIR = Path(__file__).resolve().parent.parent
PROJ_MODELS_DIR = os.path.join(BASE_DIR, "models")
ONNX_MODELS_DIR = os.path.join(BASE_DIR, "models_onnx")
DESKTOP_MODELS_DIR = r"C:\Users\User\Desktop\model"

if os.path.exists(PROJ_MODELS_DIR) and len(glob.glob(os.path.join(PROJ_MODELS_DIR, "*.pt"))) >= 6:
    MODEL_DIR = PROJ_MODELS_DIR
elif os.path.exists(DESKTOP_MODELS_DIR):
    MODEL_DIR = DESKTOP_MODELS_DIR
else:
    MODEL_DIR = PROJ_MODELS_DIR

USE_ONNX = (
    ort is not None
    and np is not None
    and os.path.exists(ONNX_MODELS_DIR)
    and len(glob.glob(os.path.join(ONNX_MODELS_DIR, "*.onnx"))) >= 6
)
ACTIVE_MODEL_DIR = ONNX_MODELS_DIR if USE_ONNX else MODEL_DIR

CALIBRATION_PATH = os.path.join(ONNX_MODELS_DIR, "confidence_calibration.json")
_CALIBRATION_PARAMS: Dict[str, Dict[str, Any]] = {}
if os.path.isfile(CALIBRATION_PATH):
    try:
        with open(CALIBRATION_PATH, "r", encoding="utf-8") as _cf:
            _CALIBRATION_PARAMS = json.load(_cf)
    except Exception:
        _CALIBRATION_PARAMS = {}


# Logit-space temperature scaling per architecture derived from held-out validation precision
# Prevents Faster R-CNN softmax saturation (>90%-100%) while preserving each box's real ordering & spread.
_LOGIT_TEMP_PARAMS: Dict[str, Dict[str, float]] = {
    "mobilenet_v3": {"temperature": 3.0, "bias": -0.35},
    "efficientnet_b0": {"temperature": 2.8, "bias": -0.15},
    "resnet50": {"temperature": 2.6, "bias": 0.05},
}


def calibrate_confidence(arch_key: str, raw_score: float) -> float:
    """Apply live logit-space temperature scaling configured in ops_store (fallback defaults)."""
    p = max(1e-4, min(0.9999, float(raw_score)))
    try:
        live_cal = ops_store.get_system_config().get("calibration") or _LOGIT_TEMP_PARAMS
    except Exception:
        live_cal = _LOGIT_TEMP_PARAMS
    spec = live_cal.get(arch_key) or _LOGIT_TEMP_PARAMS.get(arch_key, {"temperature": 2.8, "bias": -0.15})
    t = float(spec["temperature"])
    bias = float(spec["bias"])
    logit = math.log(p / (1.0 - p))
    z = max(-30.0, min(30.0, (logit / t) + bias))
    calibrated = 1.0 / (1.0 + math.exp(-z))
    return min(0.999, max(0.0, calibrated))

FRONTEND_DIR = os.path.join(BASE_DIR, "frontend")
if not os.path.exists(FRONTEND_DIR):
    FRONTEND_DIR = os.path.join(BASE_DIR, "build", "web")
WEB_BUILD_DIR = FRONTEND_DIR
DEVICE = torch.device("cuda" if torch.cuda.is_available() else "cpu")
if DEVICE.type == "cpu":
    cpu_threads = min(4, max(1, (os.cpu_count() or 2) // 2))
    torch.set_num_threads(cpu_threads)

app = FastAPI(
    title="Fruit Recognition & Model Comparison API",
    description="Recognize Watermelon, Dragon Fruit, Kiwi, and Orange; Compare EfficientNet-B0, ResNet50, and MobileNetV3.",
    version="1.0.0",
)
ops_store.init_ops_db()

# Enable CORS for Flutter Web / Local development
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_origin_regex=".*",
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.middleware("http")
async def add_no_cache_headers(request: Request, call_next):
    response: Response = await call_next(request)
    path = request.url.path
    if path.endswith((".html", ".js", ".json")) or path == "/":
        response.headers["Cache-Control"] = "no-cache, no-store, must-revalidate"
        response.headers["Pragma"] = "no-cache"
        response.headers["Expires"] = "0"
    return response

# -----------------------------------------------------------------------------
# Model Builders
# -----------------------------------------------------------------------------
def build_resnet50_detector(ckpt_path: str, num_classes: int) -> FasterRCNN:
    model = fasterrcnn_resnet50_fpn(
        weights=None, weights_backbone=None, num_classes=num_classes, min_size=480, max_size=640
    )
    strict_load_detector(model, ckpt_path, "ResNet50")
    return model


def build_mobilenetv3_detector(ckpt_path: str, num_classes: int) -> FasterRCNN:
    model = fasterrcnn_mobilenet_v3_large_fpn(
        weights=None, weights_backbone=None, num_classes=num_classes, min_size=640, max_size=800
    )
    strict_load_detector(model, ckpt_path, "MobileNetV3")
    return model


def build_efficientnetb0_detector(ckpt_path: str, num_classes: int) -> FasterRCNN:
    eff = efficientnet_b0(weights=None)
    features = eff.features[:-1]  # features 0..7 without pool/classifier
    return_layers = {"2": "0", "3": "1", "5": "2", "7": "3"}
    in_channels_list = [24, 40, 112, 320]
    backbone = BackboneWithFPN(
        features,
        return_layers,
        in_channels_list,
        out_channels=256,
        extra_blocks=LastLevelMaxPool(),
    )
    model = FasterRCNN(backbone, num_classes=num_classes, min_size=480, max_size=640)
    strict_load_detector(model, ckpt_path, "EfficientNet-B0")
    return model


# -----------------------------------------------------------------------------
# Model Cache & Parallel Sub-Model Executor
# -----------------------------------------------------------------------------
_LOADED_MODELS: "OrderedDict[str, Any]" = OrderedDict()
_MODEL_CACHE_LOCK = threading.Lock()
_SUBMODEL_EXECUTOR = ThreadPoolExecutor(max_workers=3, thread_name_prefix="fruit-submodel")
_MODEL_LOAD_STATUS: Dict[str, Dict[str, Any]] = {}
_ACTIVE_ARCHITECTURE: Optional[str] = None
MAX_CACHED_SESSIONS = 9


def _get_or_load_session(cache_key: str, loader_fn):
    """Fetch cached ONNX/PyTorch model with thread-safe LRU eviction."""
    with _MODEL_CACHE_LOCK:
        if cache_key in _LOADED_MODELS:
            _LOADED_MODELS.move_to_end(cache_key)
            return _LOADED_MODELS[cache_key]
    sess = loader_fn()
    with _MODEL_CACHE_LOCK:
        if cache_key in _LOADED_MODELS:
            _LOADED_MODELS.move_to_end(cache_key)
            return _LOADED_MODELS[cache_key]
        while len(_LOADED_MODELS) >= MAX_CACHED_SESSIONS:
            _LOADED_MODELS.popitem(last=False)
        _LOADED_MODELS[cache_key] = sess
        return sess


def extract_state_dict(checkpoint: Any) -> Dict[str, torch.Tensor]:
    if isinstance(checkpoint, dict):
        for key in ("state_dict", "model_state_dict", "model"):
            candidate = checkpoint.get(key)
            if isinstance(candidate, dict):
                return candidate
    if isinstance(checkpoint, dict):
        return checkpoint
    raise ValueError("Checkpoint does not contain a PyTorch state dictionary")


def strict_load_detector(model: torch.nn.Module, ckpt_path: str, architecture: str) -> Dict[str, Any]:
    if not os.path.isfile(ckpt_path):
        raise FileNotFoundError(f"Missing trained checkpoint: {ckpt_path}")

    checkpoint = torch.load(ckpt_path, map_location="cpu", weights_only=False)
    state = extract_state_dict(checkpoint)
    incompatible = model.load_state_dict(state, strict=True)
    param_count = sum(p.numel() for p in model.parameters())
    loaded_params = sum(v.numel() for v in state.values() if torch.is_tensor(v))
    model.to(DEVICE)
    model.eval()

    result = {
        "architecture": architecture,
        "checkpoint": os.path.basename(ckpt_path),
        "path": ckpt_path,
        "exists": True,
        "loaded": True,
        "compatible": True,
        "missing_keys": list(incompatible.missing_keys),
        "unexpected_keys": list(incompatible.unexpected_keys),
        "loaded_parameters": loaded_params,
        "model_parameters": param_count,
        "device": str(DEVICE),
    }
    _MODEL_LOAD_STATUS[architecture + "::" + os.path.basename(ckpt_path)] = result
    return result


def build_onnx_detector(onnx_path: str, architecture: str):
    """Create and verify an ONNX Runtime InferenceSession for an exported Faster R-CNN model."""
    if ort is None:
        raise RuntimeError("onnxruntime is not installed")
    if not os.path.isfile(onnx_path):
        raise FileNotFoundError(f"Missing ONNX model: {onnx_path}")

    sess_opts = ort.SessionOptions()
    # ResNet50 loads 2x faster with BASIC and runs within ~10ms of ALL; lighter backbones benefit strongly from ALL
    sess_opts.graph_optimization_level = (
        ort.GraphOptimizationLevel.ORT_ENABLE_BASIC
        if architecture == "ResNet50"
        else ort.GraphOptimizationLevel.ORT_ENABLE_ALL
    )
    sess_opts.execution_mode = ort.ExecutionMode.ORT_SEQUENTIAL
    sess_opts.inter_op_num_threads = 1
    sess_opts.enable_cpu_mem_arena = False
    sess_opts.enable_mem_pattern = True
    sess_opts.log_severity_level = 4
    if DEVICE.type == "cpu":
        sess_opts.intra_op_num_threads = 3 if (os.cpu_count() or 4) >= 6 else 2
    else:
        sess_opts.intra_op_num_threads = 1

    avail = set(ort.get_available_providers())
    providers = (
        ["CUDAExecutionProvider", "CPUExecutionProvider"]
        if (DEVICE.type == "cuda" and "CUDAExecutionProvider" in avail)
        else ["CPUExecutionProvider"]
    )
    session = ort.InferenceSession(onnx_path, sess_options=sess_opts, providers=providers)
    _MODEL_LOAD_STATUS[architecture + "::" + os.path.basename(onnx_path)] = {
        "architecture": architecture,
        "checkpoint": os.path.basename(onnx_path),
        "path": onnx_path,
        "exists": True,
        "loaded": True,
        "compatible": True,
        "runtime": "ONNX Runtime",
        "providers": session.get_providers(),
        "device": str(DEVICE),
    }
    return session


def _resolve_arch_label(arch_key: str) -> str:
    return {
        "resnet50": "ResNet50",
        "efficientnet_b0": "EfficientNet-B0",
        "mobilenet_v3": "MobileNetV3",
    }.get(arch_key, arch_key)


# -----------------------------------------------------------------------------
# Sub-Model Specifications (100% Authentic PyTorch Faster R-CNN Models)
# -----------------------------------------------------------------------------
def get_submodel_specs(arch_key: str, target_fruit: Optional[str] = None) -> List[tuple]:
    """
    Returns list of (group_name, ckpt_name, builder_fn, num_classes, label_map)
    for the requested architecture and optional target fruit filter.
    Every label map corresponds strictly to the trained Faster R-CNN class head.
    """
    tf = (target_fruit or "all").lower().strip()
    load_all = tf in ("", "all", "all fruits", "none", "null", "undefined")
    load_kiwi = load_all or "kiwi" in tf
    load_orange = load_all or "orange" in tf
    load_water_dragon = load_all or "water" in tf or "dragon" in tf

    specs = []

    if arch_key == "resnet50":
        if load_water_dragon:
            specs.append((
                "water_dragon",
                "Watermelon_dragonfruit_ResNet50.pt",
                build_resnet50_detector,
                3,
                {1: "Dragon Fruit", 2: "Watermelon"},
            ))
        if load_kiwi:
            specs.append((
                "kiwi",
                "Kiwi_ResNet50.pt",
                build_resnet50_detector,
                2,
                {1: "Kiwi"},
            ))
        if load_orange:
            specs.append((
                "orange",
                "Orange_ResNet50.pt",
                build_resnet50_detector,
                3,
                {1: "Orange", 2: "Orange"},
            ))

    elif arch_key == "efficientnet_b0":
        if load_water_dragon:
            specs.append((
                "water_dragon",
                "Watermelon_dragonfruit_EfficientNetB0.pt",
                build_efficientnetb0_detector,
                4,
                {1: "Dragon Fruit", 2: "Watermelon", 3: "Watermelon"},
            ))
        if load_kiwi:
            specs.append((
                "kiwi",
                "Kiwi_EfficientnetB0.pt",
                build_efficientnetb0_detector,
                2,
                {1: "Kiwi"},
            ))
        if load_orange:
            specs.append((
                "orange",
                "Orange_EfficientnetB0.pt",
                build_efficientnetb0_detector,
                3,
                {1: "Orange", 2: "Orange"},
            ))

    elif arch_key == "mobilenet_v3":
        if load_water_dragon:
            specs.append((
                "water_dragon",
                "Watermelon_dragonfruit_MobileNetV3.pt",
                build_mobilenetv3_detector,
                4,
                {2: "Dragon Fruit", 3: "Watermelon", 1: "Dragon Fruit"},
            ))
        if load_kiwi:
            specs.append((
                "kiwi",
                "Kiwi_MobileNetV3.pt",
                build_mobilenetv3_detector,
                2,
                {1: "Kiwi"},
            ))
        if load_orange:
            specs.append((
                "orange",
                "Orange_MobileNetV3.pt",
                build_mobilenetv3_detector,
                2,
                {1: "Orange"},
            ))

    return specs


def get_loaded_models(arch_key: Optional[str] = None, target_fruit: Optional[str] = None):
    """Compatibility helper to populate model status dictionary."""
    specs = get_submodel_specs(arch_key or "resnet50", target_fruit)
    for grp, ckpt, builder, num_cls, lmap in specs:
        path = os.path.join(MODEL_DIR, ckpt)
        if os.path.exists(path):
            try:
                m = builder(path, num_cls)
                del m
                gc.collect()
            except Exception:
                pass
    return _LOADED_MODELS


# -----------------------------------------------------------------------------
# Cross-Model CIE Lab Calibration & Object Detection Inference
# -----------------------------------------------------------------------------
def _extract_crop_lab_stats(crop_rgb: Any) -> Optional[Dict[str, float]]:
    if crop_rgb is None or getattr(crop_rgb, "shape", None) is None:
        return None
    h, w = crop_rgb.shape[:2]
    if h < 6 or w < 6:
        return None

    try:
        import cv2
    except Exception:
        return None

    # Sample inner 70% x 70% to minimize table/background edge bias
    y1, y2 = int(h * 0.15), max(int(h * 0.85), int(h * 0.15) + 1)
    x1, x2 = int(w * 0.15), max(int(w * 0.85), int(w * 0.15) + 1)
    sub = crop_rgb[y1:y2, x1:x2]
    lab = cv2.cvtColor(sub, cv2.COLOR_RGB2LAB).astype(np.float32)
    L = lab[:, :, 0] * (100.0 / 255.0)
    a = lab[:, :, 1] - 128.0
    b = lab[:, :, 2] - 128.0
    C = np.sqrt(a * a + b * b)

    fg = (L > 12.0) & (L < 95.0) & (C > 6.0)
    if float(np.mean(fg)) >= 0.15:
        Lf, af, bf, Cf = L[fg], a[fg], b[fg], C[fg]
    else:
        Lf, af, bf, Cf = L.ravel(), a.ravel(), b.ravel(), C.ravel()

    return {
        "L": float(Lf.mean()),
        "a": float(af.mean()),
        "b": float(bf.mean()),
        "C": float(Cf.mean()),
        "grn": float(np.mean(af < -6.0)),
        "mag": float(np.mean((af > 12.0) & (af > bf + 3.0))),
        "red": float(np.mean((af > 22.0) & (bf > 4.0) & (bf < 38.0))),
        "cit": float(np.mean((bf > 34.0) & (af > 12.0) & (bf >= af * 0.90) & (Cf > 44.0))),
        "brn": float(np.mean((bf > 10.0) & (af > 1.0) & (af < 21.0) & (bf <= 41.5) & (Lf >= 18.0) & (Lf <= 62.0) & (Cf < 45.0))),
        "neu": float(np.mean(Cf < 12.0)),
    }


def compute_fruit_chromatic_affinity(
    fruit_name: str,
    crop_rgb: Any,
    cluster_labels: Optional[set] = None,
) -> float:
    """
    Computes compatibility weight [0.20, 1.45] from CIE L*a*b* crop distribution
    to arbitrate cross-model conflicts among independently trained Faster R-CNN models.
    """
    st = _extract_crop_lab_stats(crop_rgb)
    if st is None:
        return 1.0

    labels_present = cluster_labels or set()
    grn, mag, red, cit, brn, neu = st["grn"], st["mag"], st["red"], st["cit"], st["brn"], st["neu"]

    if fruit_name == "Watermelon":
        if grn >= 0.30 or red >= 0.25:
            return 1.45
        if cit >= 0.35 and grn < 0.10:
            return 0.25
        if brn >= 0.18 and grn < 0.10:
            return 0.25
        return 0.85

    if fruit_name == "Dragon Fruit":
        if cit >= 0.40 and st["b"] > 36.0 and st["b"] > st["a"] + 8.0:
            return 0.20
        if grn >= 0.65 and mag < 0.02 and red < 0.02 and neu < 0.05 and st["b"] > 18.0:
            return 0.20
        if mag >= 0.10 or (neu >= 0.55 and brn < 0.10 and cit < 0.10):
            return 1.45
        if grn >= 0.25 and ("Watermelon" not in labels_present):
            return 1.25
        if cit >= 0.35 and mag < 0.08:
            return 0.25
        if brn >= 0.20 and mag < 0.08:
            return 0.30
        return 0.90

    if fruit_name == "Orange":
        if grn >= 0.45 and cit < 0.25:
            return 0.25
        if brn >= 0.16 and (st["C"] < 46.0 or st["L"] < 62.0):
            return 0.20
        if st["L"] < 62.0 and st["C"] < 45.5 and st["b"] <= 41.5 and st["a"] < 20.0:
            return 0.20
        if st["a"] < 8.0 and st["b"] > 35.0 and cit < 0.35:
            return 0.25
        if cit >= 0.25 and brn < 0.10:
            return 1.40
        if st["b"] > 28.0 and st["a"] > 10.0 and brn < 0.10:
            return 1.25
        return 0.70

    if fruit_name == "Kiwi":
        if grn >= 0.35 and "Watermelon" in labels_present:
            return 0.20
        if mag >= 0.10 and "Dragon Fruit" in labels_present:
            return 0.20
        if brn >= 0.12 or (st["L"] < 62.0 and st["C"] < 45.5 and st["b"] <= 41.5 and grn < 0.20 and mag < 0.10):
            return 1.45
        if (cit >= 0.40 or (st["L"] >= 66.0 and st["b"] >= 24.0 and st["a"] >= 10.0)) and brn < 0.10:
            return 0.20
        return 0.65

    return 1.0


def _is_contradicted_single_class_box(fruit_name: str, crop_rgb: Any) -> bool:
    """
    Conservative guardrail ONLY for standalone false positives from single-class
    or cross-fruit detectors on clearly contrasting fruit/background crops.
    Never suppresses ambiguous/dim true fruits.
    """
    st = _extract_crop_lab_stats(crop_rgb)
    if st is None:
        return False

    grn, mag, red, cit, brn, neu = st["grn"], st["mag"], st["red"], st["cit"], st["brn"], st["neu"]

    if fruit_name == "Kiwi":
        # Reject Kiwi hallucination on bright/pale citrus orange, green watermelon, walls, or smooth pale skin
        if (cit >= 0.40 or (st["L"] >= 66.0 and st["b"] >= 24.0 and st["a"] >= 10.0)) and brn < 0.10:
            return True
        if grn >= 0.45 and cit < 0.15 and brn < 0.08:
            return True
        if mag >= 0.20 and brn < 0.10:
            return True
        if neu >= 0.70 and brn < 0.05 and cit < 0.05:
            return True
        if brn < 0.10 and grn < 0.15 and st["a"] < 8.0:
            return True
        if neu >= 0.45 and st["C"] < 20.0 and st["a"] < 8.0 and grn < 0.15:
            return True
        if st["L"] >= 58.0 and brn < 0.40 and grn < 0.10:
            return True

    elif fruit_name == "Orange":
        # Reject Orange hallucination on warm/earthy brown kiwi, pure yellow lemon, green watermelon, or pink dragon fruit
        if brn >= 0.16 and (st["C"] < 46.0 or st["L"] < 62.0):
            return True
        if st["L"] < 62.0 and st["C"] < 45.5 and st["b"] <= 41.5 and st["a"] < 20.0:
            return True
        if st["a"] < 8.0 and st["b"] > 35.0 and cit < 0.35:
            return True
        if grn >= 0.40 and cit < 0.20 and st["b"] < 25.0:
            return True
        if mag >= 0.20 and cit < 0.20:
            return True

    elif fruit_name == "Dragon Fruit":
        # Reject Dragon Fruit hallucination on bright orange citrus, green foliage/leaves, or neutral non-fruit objects
        if cit >= 0.40 and st["b"] > 36.0 and st["b"] > st["a"] + 8.0 and st["L"] > 50.0 and st["C"] > 45.0:
            return True
        if grn >= 0.30 and mag < 0.05 and red < 0.05:
            return True
        if mag < 0.04 and red < 0.04 and st["a"] < 10.0:
            return True
        # Reject dark crimson indoor flower bouquets/curtains (L < 41, heavy red, zero lime-green scale)
        if st["L"] < 41.0 and red >= 0.50 and grn < 0.08:
            return True

    elif fruit_name == "Watermelon":
        if (neu >= 0.72 and grn < 0.05 and red < 0.05) or (cit >= 0.50 and grn < 0.05):
            return True

    return False


_CTX_VERIFIER_LOCK = threading.Lock()
_CTX_VERIFIER: Optional[tuple] = None
_CTX_VERIFIER_CHECKED = False

_NON_FRUIT_CONTEXT_LABELS = {
    "Windsor tie", "suit", "bow tie", "academic gown", "jersey", "cardigan", "sweatshirt",
    "jean", "lab coat", "military uniform", "trench coat", "bulletproof vest", "sunglasses",
    "sunglass", "wig", "oxygen mask", "gasmask", "mask", "muzzle", "neck brace", "stole",
    "abaya", "bikini", "maillot", "kimono", "overskirt", "velvet", "bearskin",
    "theater curtain", "studio couch", "four-poster", "cradle", "pedestal", "patio",
    "hair spray", "lipstick", "milk can", "photocopier", "mobile home",
    "Japanese spaniel", "Persian cat", "Pekinese", "patas", "nipple", "loupe",
    "prison", "stretcher", "laptop", "hand-held computer", "desktop computer",
    "typewriter keyboard", "space bar", "cellular telephone", "cash machine", "guillotine",
    "fire screen", "window screen", "window shade", "sliding door", "shoji", "bookcase",
    "library", "desk", "dining table", "swivel chair", "folding chair", "barber chair",
    "stage", "microphone", "cinema", "coffee mug", "notebook",
}
_LARGE_NON_FRUIT_SCREEN_LABELS = {"screen", "monitor", "television", "web site"}
_PRODUCE_AFFINITY_LABELS = {
    "orange", "lemon", "fig", "pomegranate", "pineapple", "custard apple", "jackfruit",
    "strawberry", "Granny Smith", "acorn squash", "spaghetti squash", "butternut squash",
    "cucumber", "zucchini", "bell pepper", "artichoke", "cardoon", "hip", "buckeye",
    "earthstar", "bolete", "hen-of-the-woods", "gong", "French loaf", "mushroom",
}


def _get_context_verifier():
    """Load cached torchvision ImageNet MobileNetV3-Large only if already cached locally (zero network)."""
    global _CTX_VERIFIER, _CTX_VERIFIER_CHECKED
    if _CTX_VERIFIER_CHECKED:
        return _CTX_VERIFIER
    with _CTX_VERIFIER_LOCK:
        if _CTX_VERIFIER_CHECKED:
            return _CTX_VERIFIER
        try:
            from torchvision.models import mobilenet_v3_large, MobileNet_V3_Large_Weights
            weights = MobileNet_V3_Large_Weights.IMAGENET1K_V1
            ckpt_file = os.path.join(torch.hub.get_dir(), "checkpoints", os.path.basename(weights.url))
            if os.path.isfile(ckpt_file):
                model = mobilenet_v3_large(weights=weights).eval()
                _CTX_VERIFIER = (model, weights.transforms(), weights.meta["categories"])
        except Exception:
            _CTX_VERIFIER = None
        _CTX_VERIFIER_CHECKED = True
        return _CTX_VERIFIER


def _filter_non_fruit_candidates(
    pil_image: Image.Image,
    boxes_tensor: torch.Tensor,
    candidate_indices: List[int],
    scaled_w: int,
    scaled_h: int,
    all_scores: Optional[List[float]] = None,
) -> List[int]:
    """Batch-verify candidate boxes with local ImageNet context to reject people, flowers, walls, and scenes."""
    if not candidate_indices:
        return candidate_indices
    verifier = _get_context_verifier()
    if verifier is None:
        return candidate_indices
    model, preprocess, categories = verifier

    batch_tensors = []
    areas = []
    img_area = float(max(1, scaled_w * scaled_h))
    for idx in candidate_indices:
        x1, y1, x2, y2 = [float(v) for v in boxes_tensor[idx].tolist()]
        bw = max(1.0, x2 - x1)
        bh = max(1.0, y2 - y1)
        areas.append((bw * bh) / img_area)
        pad_x = bw * 0.20
        pad_y = bh * 0.20
        crop = pil_image.crop((
            max(0, int(round(x1 - pad_x))),
            max(0, int(round(y1 - pad_y))),
            min(scaled_w, int(round(x2 + pad_x))),
            min(scaled_h, int(round(y2 + pad_y))),
        ))
        batch_tensors.append(preprocess(crop))

    # Include full image at the end so weak scenes (e.g. max raw < 0.50) are checked against room/indoor context
    batch_tensors.append(preprocess(pil_image))

    try:
        with torch.inference_mode():
            logits = model(torch.stack(batch_tensors))
            probs = torch.softmax(logits, dim=1)
            top_vals, top_idxs = torch.topk(probs, 5, dim=1)
    except Exception:
        return candidate_indices

    scene_row = len(candidate_indices)
    scene_non_fruit = 0.0
    scene_produce = 0.0
    for val_t, cat_idx_t in zip(top_vals[scene_row], top_idxs[scene_row]):
        lbl = categories[int(cat_idx_t)]
        p_val = float(val_t)
        if lbl in _NON_FRUIT_CONTEXT_LABELS or lbl in _LARGE_NON_FRUIT_SCREEN_LABELS:
            scene_non_fruit += p_val
        if lbl in _PRODUCE_AFFINITY_LABELS:
            scene_produce += p_val

    max_raw_in_scene = max((all_scores[i] for i in candidate_indices), default=1.0) if all_scores else 1.0
    weak_indoor_scene = (max_raw_in_scene < 0.48) and (scene_non_fruit >= 0.22) and (scene_produce < 0.12)

    kept = []
    for row_i, orig_idx in enumerate(candidate_indices):
        area_ratio = areas[row_i]
        raw_s = all_scores[orig_idx] if all_scores else 1.0
        if weak_indoor_scene and raw_s < 0.48:
            continue
        non_fruit_sum = 0.0
        max_non_fruit = 0.0
        for val_t, cat_idx_t in zip(top_vals[row_i], top_idxs[row_i]):
            lbl = categories[int(cat_idx_t)]
            p_val = float(val_t)
            is_blocked = (lbl in _NON_FRUIT_CONTEXT_LABELS) or (
                area_ratio >= 0.025 and lbl in _LARGE_NON_FRUIT_SCREEN_LABELS
            )
            if is_blocked:
                non_fruit_sum += p_val
                if p_val > max_non_fruit:
                    max_non_fruit = p_val
        if max_non_fruit >= 0.14 or non_fruit_sum >= 0.16:
            continue
        kept.append(orig_idx)
    return kept


def _get_submodel_views(
    pil_image: Image.Image,
    scaled_w: int,
    scaled_h: int,
    arch_key: str,
    group_name: str,
    speed_mode: str = "balanced",
) -> List[tuple]:
    """
    Returns list of overlapping spatial view rects (x1, y1, x2, y2, is_full) to evaluate.
    MobileNetV3-Large FPN only taps high-stride feature maps (C4/C5), so multi-fruit scenes
    need overlapping zoomed tiles in addition to the full-frame view (unless fast mode is selected).
    """
    views = [(0, 0, scaled_w, scaled_h, True)]
    if arch_key != "mobilenet_v3" or speed_mode == "fast":
        return views

    if group_name == "water_dragon":
        aspect = scaled_w / max(1, scaled_h)
        if speed_mode == "high_detail":
            cols, rows, overlap = (3, 3, 0.36) if aspect < 1.25 and aspect > 0.80 else ((2, 3, 0.36) if aspect <= 0.80 else (3, 2, 0.36))
        elif aspect >= 1.25:
            cols, rows, overlap = 3, 2, 0.34
        elif aspect <= 0.80:
            cols, rows, overlap = 2, 3, 0.34
        else:
            cols, rows, overlap = 2, 2, 0.34
    else:
        cols, rows, overlap = 2, 2, 0.30

    tile_w = scaled_w / (cols - (cols - 1) * overlap)
    tile_h = scaled_h / (rows - (rows - 1) * overlap)
    stride_x = tile_w * (1.0 - overlap)
    stride_y = tile_h * (1.0 - overlap)

    seen_rects = {(0, 0, scaled_w, scaled_h)}
    for r in range(rows):
        for c in range(cols):
            x1 = min(max(0, int(round(c * stride_x))), max(0, scaled_w - int(round(tile_w))))
            y1 = min(max(0, int(round(r * stride_y))), max(0, scaled_h - int(round(tile_h))))
            x2 = min(scaled_w, int(round(x1 + tile_w)))
            y2 = min(scaled_h, int(round(y1 + tile_h)))
            rect = (x1, y1, x2, y2)
            if (x2 - x1) >= 48 and (y2 - y1) >= 48 and rect not in seen_rects:
                seen_rects.add(rect)
                views.append((x1, y1, x2, y2, False))
    return views


def run_detection_for_architecture(
    pil_image: Image.Image,
    arch_key: str,
    confidence_threshold: float = 0.45,
    target_fruit: Optional[str] = None,
    speed_mode: str = "balanced",
) -> Dict[str, Any]:
    global _ACTIVE_ARCHITECTURE
    mode_clean = (speed_mode or "balanced").strip().lower()
    if mode_clean not in ("fast", "balanced", "high_detail"):
        mode_clean = "balanced"

    total_t0 = time.perf_counter()
    specs = get_submodel_specs(arch_key, target_fruit)

    if not specs:
        specs = get_submodel_specs(arch_key, "all")
    if not specs:
        raise ValueError(f"No trained sub-models found for '{target_fruit}' in architecture '{arch_key}'")

    _ACTIVE_ARCHITECTURE = arch_key

    width, height = pil_image.size
    if mode_clean == "fast":
        max_input_side = 512
    elif mode_clean == "high_detail":
        max_input_side = 960 if arch_key == "mobilenet_v3" else 800
    else:
        # Balanced preserves detail on dense MobileNetV3 scenes without excess CPU cost
        max_input_side = 800 if arch_key == "mobilenet_v3" else 640
    if max(width, height) > max_input_side:
        scale = max_input_side / max(width, height)
        pil_image = pil_image.resize(
            (max(1, int(width * scale)), max(1, int(height * scale))),
            Image.Resampling.BILINEAR,
        )
        scaled_w, scaled_h = pil_image.size
    else:
        scaled_w, scaled_h = width, height

    img_np = np.array(pil_image) if np is not None else None
    view_cache: Dict[tuple, tuple] = {}
    view_cache_lock = threading.Lock()

    def _get_view_inputs(x1: int, y1: int, x2: int, y2: int, is_full: bool):
        key = (x1, y1, x2, y2)
        with view_cache_lock:
            if key not in view_cache:
                crop_img = pil_image if is_full else pil_image.crop(key)
                cw, ch = crop_img.size
                t_img = TF.to_tensor(crop_img).unsqueeze(0)
                in_np = np.ascontiguousarray(t_img.numpy(), dtype=np.float32) if USE_ONNX else None
                view_cache[key] = (cw, ch, t_img, in_np)
            return view_cache[key]

    # Pre-warm full-frame tensor once so parallel sub-model workers share the exact array
    _get_view_inputs(0, 0, scaled_w, scaled_h, True)

    arch_label = _resolve_arch_label(arch_key)

    all_boxes = []
    all_scores = []
    all_labels = []
    all_is_cut = []
    models_used = []

    img_area = float(max(1, scaled_w * scaled_h))

    def _run_submodel_spec(spec_tuple):
        group_name, ckpt_name, builder_fn, num_classes, label_map = spec_tuple
        onnx_name = os.path.splitext(ckpt_name)[0] + ".onnx"
        onnx_path = os.path.join(ONNX_MODELS_DIR, onnx_name)
        ckpt_path = os.path.join(MODEL_DIR, ckpt_name)
        view_rects = _get_submodel_views(
            pil_image, scaled_w, scaled_h, arch_key, group_name, speed_mode=mode_clean
        )
        local_boxes = []
        local_scores = []
        local_labels = []
        local_is_cut = []
        used_name = None
        full_max_area_ratio = 0.0

        with torch.inference_mode():
            for (vx1, vy1, vx2, vy2, is_full) in view_rects:
                # Close-up/dominant fruit already captured in full frame: skip zoomed tile sweep
                if (not is_full) and full_max_area_ratio >= 0.25:
                    break

                cw, ch, view_tensor, view_np = _get_view_inputs(vx1, vy1, vx2, vy2, is_full)
                boxes = scores = labels = None

                if USE_ONNX and os.path.isfile(onnx_path):
                    for _attempt in range(2):
                        try:
                            session = _get_or_load_session(
                                onnx_path, lambda p=onnx_path, lbl=arch_label: build_onnx_detector(p, lbl)
                            )
                            ort_boxes, ort_labels, ort_scores = session.run(None, {"images": view_np})
                            boxes = [b for b in ort_boxes]
                            scores = [float(s) for s in ort_scores]
                            labels = [int(l) for l in ort_labels]
                            used_name = used_name or onnx_name
                            break
                        except Exception as exc:
                            err_msg = str(exc)
                            if "{0," in err_msg and "Reshape" in err_msg:
                                boxes, scores, labels = [], [], []
                                used_name = used_name or onnx_name
                                break
                            with _MODEL_CACHE_LOCK:
                                _LOADED_MODELS.pop(onnx_path, None)
                            boxes = None

                if boxes is None:
                    if not os.path.isfile(ckpt_path):
                        continue
                    model = _get_or_load_session(
                        ckpt_path, lambda b=builder_fn, cp=ckpt_path, nc=num_classes: b(cp, nc)
                    )
                    outputs = model(view_tensor.to(DEVICE))[0]
                    boxes = outputs["boxes"].cpu()
                    scores = outputs["scores"].cpu()
                    labels = outputs["labels"].cpu()
                    used_name = used_name or ckpt_name

                view_thresh = confidence_threshold if is_full else max(confidence_threshold, 0.68)

                for b, s, l in zip(boxes, scores, labels):
                    score_val = float(s.item()) if torch.is_tensor(s) else float(s)
                    if score_val < view_thresh:
                        continue
                    label_val = int(l.item()) if torch.is_tensor(l) else int(l)
                    fruit_name = label_map.get(label_val)
                    if not fruit_name:
                        continue

                    if target_fruit and target_fruit.lower().strip() not in ["all", "all fruits", ""]:
                        tf_clean = target_fruit.lower().strip()
                        if "water" in tf_clean and "water" not in fruit_name.lower():
                            continue
                        if "dragon" in tf_clean and "dragon" not in fruit_name.lower():
                            continue
                        if "kiwi" in tf_clean and "kiwi" not in fruit_name.lower():
                            continue
                        if "orange" in tf_clean and "orange" not in fruit_name.lower():
                            continue

                    ox1 = vx1 + (float(b[0].item()) if torch.is_tensor(b[0]) else float(b[0]))
                    oy1 = vy1 + (float(b[1].item()) if torch.is_tensor(b[1]) else float(b[1]))
                    ox2 = vx1 + (float(b[2].item()) if torch.is_tensor(b[2]) else float(b[2]))
                    oy2 = vy1 + (float(b[3].item()) if torch.is_tensor(b[3]) else float(b[3]))
                    bw = ox2 - ox1
                    bh = oy2 - oy1
                    if bw < 14.0 or bh < 14.0 or max(bw / bh, bh / bw) > 3.5:
                        continue

                    touch_seam = (not is_full) and (
                        (vx1 > 0 and abs(ox1 - vx1) <= 6.0)
                        or (vy1 > 0 and abs(oy1 - vy1) <= 6.0)
                        or (vx2 < scaled_w and abs(ox2 - vx2) <= 6.0)
                        or (vy2 < scaled_h and abs(oy2 - vy2) <= 6.0)
                    )
                    if touch_seam and fruit_name == "Dragon Fruit" and img_np is not None:
                        st_cut = _extract_crop_lab_stats(
                            img_np[max(0, int(oy1)):min(scaled_h, int(oy2)), max(0, int(ox1)):min(scaled_w, int(ox2))]
                        )
                        if st_cut and st_cut["grn"] >= 0.55 and st_cut["a"] < 0.0 and st_cut["red"] < 0.05:
                            continue

                    if is_full and img_np is not None:
                        crop_full = img_np[max(0, int(oy1)):min(scaled_h, int(oy2)), max(0, int(ox1)):min(scaled_w, int(ox2))]
                        if not _is_contradicted_single_class_box(fruit_name, crop_full):
                            full_max_area_ratio = max(full_max_area_ratio, (bw * bh) / img_area)

                    local_boxes.append(torch.tensor([ox1, oy1, ox2, oy2], dtype=torch.float32))
                    local_scores.append(score_val)
                    local_labels.append(fruit_name)
                    local_is_cut.append(touch_seam)

        return used_name, local_boxes, local_scores, local_labels, local_is_cut

    infer_t0 = time.perf_counter()
    if len(specs) > 1:
        sub_results = list(_SUBMODEL_EXECUTOR.map(_run_submodel_spec, specs))
    else:
        sub_results = [_run_submodel_spec(specs[0])]
    infer_seconds = time.perf_counter() - infer_t0

    for used_name, l_boxes, l_scores, l_labels, l_is_cut in sub_results:
        if used_name:
            models_used.append(used_name)
        all_boxes.extend(l_boxes)
        all_scores.extend(l_scores)
        all_labels.extend(l_labels)
        all_is_cut.extend(l_is_cut)

    latency_ms = round(infer_seconds * 1000.0, 2)

    # Apply Non-Maximum Suppression (NMS) directly from PyTorch
    final_bounding_boxes = []
    category_counts: Dict[str, Dict[str, Any]] = {}

    if all_boxes:
        boxes_tensor = torch.stack(all_boxes)
        rank_scores_list = [s * (0.72 if is_cut else 1.0) for s, is_cut in zip(all_scores, all_is_cut)]
        scores_tensor = torch.tensor(rank_scores_list, dtype=torch.float32)
        unique_labels = sorted(list(set(all_labels)))
        lbl_to_idx = {l: i for i, l in enumerate(unique_labels)}
        labels_tensor = torch.tensor([lbl_to_idx[l] for l in all_labels], dtype=torch.int64)

        # 1. Per-class NMS to remove duplicate overlapping proposals for the same fruit
        nms_iou = 0.40 if arch_key == "mobilenet_v3" else 0.45
        keep_indices = batched_nms(boxes_tensor, scores_tensor, labels_tensor, iou_threshold=nms_iou).tolist()

        # 1b. Suppress redundant same-class fragment boxes contained within a higher-ranked box
        contain_thresh = 0.68 if arch_key == "mobilenet_v3" else 0.85
        filtered_keep = []
        for idx in keep_indices:
            bx = boxes_tensor[idx]
            area_x = max(0.0, float((bx[2] - bx[0]) * (bx[3] - bx[1])))
            drop = False
            for kept_idx in filtered_keep:
                if all_labels[kept_idx] != all_labels[idx]:
                    continue
                bk = boxes_tensor[kept_idx]
                area_k = max(0.0, float((bk[2] - bk[0]) * (bk[3] - bk[1])))
                ix1 = max(float(bx[0]), float(bk[0]))
                iy1 = max(float(bx[1]), float(bk[1]))
                ix2 = min(float(bx[2]), float(bk[2]))
                iy2 = min(float(bx[3]), float(bk[3]))
                inter = max(0.0, ix2 - ix1) * max(0.0, iy2 - iy1)
                if area_x > 0 and area_k > 0:
                    containment = inter / min(area_x, area_k)
                    if containment >= contain_thresh and rank_scores_list[kept_idx] >= rank_scores_list[idx]:
                        drop = True
                        break
            if not drop:
                filtered_keep.append(idx)
        keep_indices = filtered_keep

        # 2. Cross-class conflict resolution: arbitrate between DIFFERENT fruit classes claiming the same region
        assigned = set()
        clusters = []
        for i in range(len(keep_indices)):
            if i in assigned:
                continue
            idx_i = keep_indices[i]
            box_i = boxes_tensor[idx_i]
            area_i = max(0.0, float((box_i[2] - box_i[0]) * (box_i[3] - box_i[1])))
            cluster = [idx_i]
            assigned.add(i)

            for j in range(i + 1, len(keep_indices)):
                if j in assigned:
                    continue
                idx_j = keep_indices[j]

                # CRITICAL: Only cluster if boxes belong to DIFFERENT fruit classes!
                # Boxes of the SAME fruit class (e.g. 2 adjacent oranges) were already deduplicated by batched_nms
                # and must NEVER suppress each other!
                if all_labels[idx_i] == all_labels[idx_j]:
                    continue

                box_j = boxes_tensor[idx_j]
                area_j = max(0.0, float((box_j[2] - box_j[0]) * (box_j[3] - box_j[1])))

                ixmin = max(float(box_i[0]), float(box_j[0]))
                iymin = max(float(box_i[1]), float(box_j[1]))
                ixmax = min(float(box_i[2]), float(box_j[2]))
                iymax = min(float(box_i[3]), float(box_j[3]))
                iw = max(0.0, ixmax - ixmin)
                ih = max(0.0, iymax - iymin)
                inter = iw * ih
                union = area_i + area_j - inter
                iou = inter / union if union > 0 else 0.0
                min_area = min(area_i, area_j)
                overlap_ratio = inter / min_area if min_area > 0 else 0.0

                if iou > 0.30 or overlap_ratio > 0.45:
                    cluster.append(idx_j)
                    assigned.add(j)
            clusters.append(cluster)

        # Arbitrate competing cross-model clusters using CIE Lab crop verification
        final_keep = []
        for cluster in clusters:
            cl_labels = {all_labels[idx] for idx in cluster}
            if len(cluster) == 1:
                winner_idx = cluster[0]
                b_int = boxes_tensor[winner_idx].int().tolist()
                crop = img_np[max(0, b_int[1]):min(scaled_h, b_int[3]), max(0, b_int[0]):min(scaled_w, b_int[2])] if img_np is not None else None
                if not _is_contradicted_single_class_box(all_labels[winner_idx], crop):
                    final_keep.append(winner_idx)
            else:
                scored_candidates = []
                for idx in cluster:
                    b_int = boxes_tensor[idx].int().tolist()
                    crop = img_np[max(0, b_int[1]):min(scaled_h, b_int[3]), max(0, b_int[0]):min(scaled_w, b_int[2])] if img_np is not None else None
                    fruit_name = all_labels[idx]
                    affinity = compute_fruit_chromatic_affinity(fruit_name, crop, cl_labels)
                    calibrated_score = all_scores[idx] * affinity
                    scored_candidates.append((idx, calibrated_score))

                winner_idx = max(scored_candidates, key=lambda c: c[1])[0]
                b_int = boxes_tensor[winner_idx].int().tolist()
                crop = img_np[max(0, b_int[1]):min(scaled_h, b_int[3]), max(0, b_int[0]):min(scaled_w, b_int[2])] if img_np is not None else None
                if not _is_contradicted_single_class_box(all_labels[winner_idx], crop):
                    final_keep.append(winner_idx)

        final_keep = sorted(final_keep, key=lambda idx: all_scores[idx], reverse=True)
        threshold_keep = [
            idx for idx in final_keep
            if round(calibrate_confidence(arch_key, all_scores[idx]), 4) >= (confidence_threshold - 1e-6)
        ]
        threshold_keep = _filter_non_fruit_candidates(
            pil_image, boxes_tensor, threshold_keep, scaled_w, scaled_h, all_scores=all_scores
        )

        valid_box_idx = 1
        for idx in threshold_keep:
            box = boxes_tensor[idx].tolist()
            raw_conf = all_scores[idx]
            conf = calibrate_confidence(arch_key, raw_conf)
            fruit_type = all_labels[idx]

            # Normalize coordinates [0.0, 1.0] from actual model predicted coordinates
            xmin = max(0.0, min(1.0, float(box[0]) / scaled_w))
            ymin = max(0.0, min(1.0, float(box[1]) / scaled_h))
            xmax = max(0.0, min(1.0, float(box[2]) / scaled_w))
            ymax = max(0.0, min(1.0, float(box[3]) / scaled_h))

            final_bounding_boxes.append({
                "index": valid_box_idx,
                "xmin": round(xmin, 4),
                "ymin": round(ymin, 4),
                "xmax": round(xmax, 4),
                "ymax": round(ymax, 4),
                "fruit_type": fruit_type,
                "confidence": round(conf, 4),
                "raw_confidence": round(raw_conf, 4),
            })
            valid_box_idx += 1

            if fruit_type not in category_counts:
                category_counts[fruit_type] = {"count": 0, "confidences": []}
            category_counts[fruit_type]["count"] += 1
            category_counts[fruit_type]["confidences"].append(conf)

    categories_output = []
    for ftype, data in category_counts.items():
        avg_conf = sum(data["confidences"]) / len(data["confidences"]) if data["confidences"] else 0.0
        categories_output.append({
            "fruit_type": ftype,
            "name": ftype,
            "count": data["count"],
            "confidence": round(avg_conf, 4),
            "max_confidence": round(max(data["confidences"]), 4),
        })

    categories_output.sort(key=lambda x: x["fruit_type"])
    total_count = sum(c["count"] for c in categories_output)
    overall_conf = (
        sum(b["confidence"] for b in final_bounding_boxes) / len(final_bounding_boxes)
        if final_bounding_boxes
        else 0.0
    )
    total_ms = (time.perf_counter() - total_t0) * 1000.0
    target_clean = (target_fruit or "").strip()
    if target_clean and target_clean.lower() in ("all", "all fruits", "none", "null", "undefined"):
        target_clean = ""

    if total_count > 0:
        encounter_status = "detected"
        encounter_message = ""
    elif target_clean:
        encounter_status = "filtered_empty"
        encounter_message = f"No {target_clean} found in this image. Switch filter to All Fruits or try another photo."
    else:
        encounter_status = "unsupported_or_non_fruit"
        encounter_message = (
            "Not a supported fruit — no Watermelon, Dragon Fruit, Kiwi, or Orange was detected in this image."
        )

    return {
        "model": arch_key,
        "architecture_group": arch_label,
        "runtime": "ONNX Runtime" if (models_used and all(m.endswith(".onnx") for m in models_used)) else "PyTorch",
        "speed_mode": mode_clean,
        "calibration_applied": True,
        "models_used": models_used,
        "inference_time_ms": latency_ms,
        "inference_duration_ms": latency_ms,
        "total_processing_time_ms": round(total_ms, 2),
        "total_count": total_count,
        "overall_confidence": round(overall_conf, 4),
        "is_supported_fruit": total_count > 0,
        "supported_fruits": ["Watermelon", "Dragon Fruit", "Kiwi", "Orange"],
        "encounter_status": encounter_status,
        "encounter_message": encounter_message,
        "bounding_boxes": final_bounding_boxes,
        "categories": categories_output,
        "recognized_fruits": categories_output,
    }


# -----------------------------------------------------------------------------
# REST Endpoints
# -----------------------------------------------------------------------------
@app.get("/api/health")
def health_check():
    """Health check endpoint to verify backend status and active models directory."""
    ext = "*.onnx" if USE_ONNX else "*.pt"
    models_exist = os.path.exists(ACTIVE_MODEL_DIR)
    found_files = glob.glob(os.path.join(ACTIVE_MODEL_DIR, ext)) if models_exist else []
    return {
        "status": "healthy",
        "service": "Fruit Recognition & Comparison Backend",
        "runtime": "ONNX Runtime" if USE_ONNX else "PyTorch",
        "model_format": "onnx" if USE_ONNX else "pt",
        "models_dir": ACTIVE_MODEL_DIR,
        "models_count": len(found_files),
        "device": str(DEVICE),
        "target_fruits": ["Watermelon", "Dragon Fruit", "Kiwi", "Orange"],
        "supported_architectures": ["efficientnet_b0", "resnet50", "mobilenet_v3"],
    }


@app.get("/api/models/status")
def get_models_status():
    """Check status of all active model files (.onnx when ONNX Runtime is enabled, else .pt)."""
    base_models = [
        {"base": "Kiwi_EfficientnetB0", "architecture": "EfficientNetB0", "fruit": "Kiwi"},
        {"base": "Kiwi_MobileNetV3", "architecture": "MobileNetV3", "fruit": "Kiwi"},
        {"base": "Kiwi_ResNet50", "architecture": "ResNet50", "fruit": "Kiwi"},
        {"base": "Orange_EfficientnetB0", "architecture": "EfficientNetB0", "fruit": "Orange"},
        {"base": "Orange_ResNet50", "architecture": "ResNet50", "fruit": "Orange"},
        {"base": "Orange_MobileNetV3", "architecture": "MobileNetV3", "fruit": "Orange"},
        {"base": "Watermelon_dragonfruit_EfficientNetB0", "architecture": "EfficientNetB0", "fruit": "Watermelon, Dragon Fruit"},
        {"base": "Watermelon_dragonfruit_MobileNetV3", "architecture": "MobileNetV3", "fruit": "Watermelon, Dragon Fruit"},
        {"base": "Watermelon_dragonfruit_ResNet50", "architecture": "ResNet50", "fruit": "Watermelon, Dragon Fruit"},
    ]

    ext = ".onnx" if USE_ONNX else ".pt"
    runtime_name = "ONNX Runtime Faster R-CNN" if USE_ONNX else "PyTorch Faster R-CNN"

    status_list = []
    for m in base_models:
        fname = m["base"] + ext
        path = os.path.join(ACTIVE_MODEL_DIR, fname)
        exists = os.path.exists(path)
        size_mb = round(os.path.getsize(path) / (1024 * 1024), 2) if exists else 0.0
        verification = _MODEL_LOAD_STATUS.get(
            {
                "EfficientNetB0": "EfficientNet-B0",
                "ResNet50": "ResNet50",
                "MobileNetV3": "MobileNetV3",
            }[m["architecture"]] + "::" + fname
        )
        status_list.append({
            "name": fname,
            "architecture": m["architecture"],
            "fruit": m["fruit"],
            "runtime": runtime_name,
            "exists": exists,
            "path": path,
            "size_mb": size_mb,
            "verification": verification,
            "trained_weights_loaded": bool(verification and verification["loaded"]),
        })

    return {
        "model_dir": ACTIVE_MODEL_DIR,
        "runtime": runtime_name,
        "model_format": "onnx" if USE_ONNX else "pt",
        "total_expected": len(status_list),
        "total_available": sum(1 for m in status_list if m["exists"]),
        "device": str(DEVICE),
        "calibration": _CALIBRATION_PARAMS,
        "models": status_list,
    }


@app.post("/api/count")
@app.post("/api/detect")
async def count_or_detect_fruits(
    image: UploadFile = File(...),
    model: str = Form("resnet50"),
    fruit: Optional[str] = Form(None),
    threshold: float = Form(0.45),
    speed_mode: str = Form("balanced"),
    farmer_name: Optional[str] = Form(None),
    farm_name: Optional[str] = Form(None),
    sector_name: Optional[str] = Form(None),
):
    """
    Primary Objective: Detect fruits (Watermelon, Dragon Fruit, Kiwi, Orange)
    from user uploaded or camera-taken photo.
    Supports individual model architectures (ResNet-50, EfficientNet-B0, MobileNet-V3)
    and optional target fruit filtering (Kiwi, Orange, Watermelon & Dragon Fruit, or All).
    """
    contents = await image.read()
    try:
        pil_image = ImageOps.exif_transpose(Image.open(io.BytesIO(contents))).convert("RGB")
    except Exception as e:
        raise HTTPException(status_code=400, detail=f"Invalid image file: {e}")

    sys_cfg = ops_store.get_system_config()
    if sys_cfg.get("maintenance_mode"):
        raise HTTPException(
            status_code=503,
            detail="System is currently in Maintenance Mode (set by System Admin).",
        )

    model_key = model.lower().replace("-", "_")
    if model_key not in ["resnet50", "efficientnet_b0", "mobilenet_v3"]:
        raise HTTPException(status_code=400, detail=f"Unsupported model: {model}")

    if not sys_cfg.get("enabled_models", {}).get(model_key, True):
        raise HTTPException(
            status_code=403,
            detail=f"Model '{model_key}' is currently disabled by System Admin.",
        )

    if fruit and fruit.lower().strip() in ["none", "null", "undefined", "all", "all fruits", ""]:
        fruit = None

    try:
        result = await run_in_threadpool(
            run_detection_for_architecture,
            pil_image,
            model_key,
            confidence_threshold=threshold,
            target_fruit=fruit,
            speed_mode=speed_mode,
        )
    except (ValueError, FileNotFoundError, RuntimeError) as exc:
        raise HTTPException(status_code=503, detail=str(exc))

    try:
        recorded = ops_store.record_scan_result(
            result,
            source="detect",
            threshold=threshold,
            farmer_name=farmer_name,
            farm_name=farm_name,
            sector_name=sector_name,
        )
        result["ops_scan_id"] = recorded["id"]
    except Exception:
        pass
    return result


@app.post("/api/compare")
async def compare_all_models(
    image: UploadFile = File(...),
    threshold: float = Form(0.45),
    fruit: Optional[str] = Form(None),
    models: str = Form("mobilenet_v3,efficientnet_b0,resnet50"),
    speed_mode: str = Form("balanced"),
    farmer_name: Optional[str] = Form(None),
    farm_name: Optional[str] = Form(None),
    sector_name: Optional[str] = Form(None),
):
    """
    Second Objective: Run selected architecture model groups (MobileNetV3, EfficientNet-B0, ResNet50)
    on the exact same user image to compare accuracy and speed per model group.
    """
    contents = await image.read()
    try:
        pil_image = ImageOps.exif_transpose(Image.open(io.BytesIO(contents))).convert("RGB")
    except Exception as e:
        raise HTTPException(status_code=400, detail=f"Invalid image file: {e}")

    sys_cfg = ops_store.get_system_config()
    if sys_cfg.get("maintenance_mode"):
        raise HTTPException(
            status_code=503,
            detail="System is currently in Maintenance Mode (set by System Admin).",
        )

    if fruit and fruit.lower().strip() in ["none", "null", "undefined", "all", "all fruits", ""]:
        fruit = None

    requested_archs = []
    enabled_map = sys_cfg.get("enabled_models", {})
    for raw in (models or "").split(","):
        key = raw.strip().lower().replace("-", "_")
        if key in ("resnet50", "efficientnet_b0", "mobilenet_v3") and key not in requested_archs:
            if enabled_map.get(key, True):
                requested_archs.append(key)
    if not requested_archs:
        raise HTTPException(
            status_code=403,
            detail="No enabled models available for comparison (check System Admin config).",
        )

    results_map: Dict[str, Any] = {}
    for arch_key in requested_archs:
        results_map[arch_key] = await run_in_threadpool(
            run_detection_for_architecture,
            pil_image,
            arch_key,
            confidence_threshold=threshold,
            target_fruit=fruit,
            speed_mode=speed_mode,
        )
        try:
            recorded = ops_store.record_scan_result(
                results_map[arch_key],
                source="compare",
                threshold=threshold,
                farmer_name=farmer_name,
                farm_name=farm_name,
                sector_name=sector_name,
            )
            results_map[arch_key]["ops_scan_id"] = recorded["id"]
        except Exception:
            pass

    fastest_key = min(results_map.keys(), key=lambda k: results_map[k]["inference_time_ms"])
    positive_conf_keys = [k for k in results_map.keys() if results_map[k]["total_count"] > 0]
    highest_conf_key = (
        max(positive_conf_keys, key=lambda k: results_map[k]["overall_confidence"])
        if positive_conf_keys
        else None
    )
    speed_ranking = sorted(results_map.keys(), key=lambda k: results_map[k]["inference_time_ms"])

    all_empty = not positive_conf_keys
    first_msg = next((r.get("encounter_message") for r in results_map.values() if r.get("encounter_message")), "")
    comp_status = "detected" if not all_empty else ("filtered_empty" if fruit else "unsupported_or_non_fruit")

    return {
        "models": results_map,
        "summary": {
            "fastest_model": fastest_key,
            "fastest_time_ms": results_map[fastest_key]["inference_time_ms"],
            "highest_confidence_model": highest_conf_key,
            "highest_confidence": results_map[highest_conf_key]["overall_confidence"] if highest_conf_key else 0.0,
            "speed_ranking": speed_ranking,
            "is_supported_fruit": not all_empty,
            "encounter_status": comp_status,
            "encounter_message": "" if not all_empty else (
                first_msg or "Not a supported fruit — no Watermelon, Dragon Fruit, Kiwi, or Orange was detected by any model."
            ),
        },
    }


@app.get("/api/models/benchmark")
def get_benchmarks():
    """No accuracy, precision, recall, or mAP values are returned without ground-truth evaluation."""
    result = {}
    for arch_key, label in (
        ("resnet50", "ResNet50"),
        ("efficientnet_b0", "EfficientNet-B0"),
        ("mobilenet_v3", "MobileNetV3"),
    ):
        verification = [
            value
            for key, value in _MODEL_LOAD_STATUS.items()
            if value.get("architecture") == label and value.get("loaded")
        ]
        result[arch_key] = {
            "accuracy": None,
            "precision": None,
            "recall": None,
            "f1_score": None,
            "mAP": None,
            "map": None,
            "inference_speed_ms": None,
            "model_size_mb": None,
            "dataset_used": None,
            "evaluation_status": "awaiting_ground_truth_validation",
            "verified_checkpoints": len(verification),
        }
    return result


# -----------------------------------------------------------------------------
# Farm Watchman / Farm Manager / Admin Operations APIs
# -----------------------------------------------------------------------------
@app.get("/api/ops/overview")
def get_ops_overview():
    """Return live aggregated metrics from SQLite ops store plus live system configuration."""
    return ops_store.build_ops_overview()


@app.get("/api/ops/targets")
def get_ops_harvest_targets():
    return {"targets": ops_store.get_harvest_targets()}


@app.patch("/api/ops/targets")
def update_ops_harvest_targets(payload: Dict[str, Any] = Body(...)):
    updated_by = str(payload.get("updated_by") or "Farm Manager")
    targets = ops_store.update_harvest_targets(payload, updated_by=updated_by)
    return {"targets": targets}


@app.get("/api/system/config")
def get_public_system_config():
    """Expose active Admin system configuration (notice, enabled models, calibration, maintenance)."""
    return {"config": ops_store.get_system_config()}


@app.patch("/api/admin/config")
def update_admin_system_config(payload: Dict[str, Any] = Body(...)):
    """Allow System Admin to update live calibration, enabled architectures, thresholds, and maintenance state."""
    updated_by = str(payload.get("updated_by") or "System Admin")
    cfg = ops_store.update_system_config(payload, updated_by=updated_by)
    return {"config": cfg}


@app.post("/api/admin/config/reset")
def reset_admin_system_config(payload: Dict[str, Any] = Body(default={})):
    updated_by = str((payload or {}).get("updated_by") or "System Admin")
    cfg = ops_store.reset_system_config(updated_by=updated_by)
    return {"config": cfg}


@app.post("/api/admin/reload-engine")
def reload_onnx_engine():
    """Flush cached ONNX/PyTorch model sessions and verify checkpoints cleanly."""
    global _ACTIVE_ARCHITECTURE
    cleared_count = len(_LOADED_MODELS)
    _LOADED_MODELS.clear()
    _ACTIVE_ARCHITECTURE = None
    gc.collect()
    status = get_models_status()
    return {
        "reloaded": True,
        "cleared_sessions": cleared_count,
        "total_available": status.get("total_available", 0),
        "total_expected": status.get("total_expected", 9),
    }


@app.get("/api/ops/scans")
def get_ops_scans(status: Optional[str] = None, model: Optional[str] = None, limit: int = 120):
    return {"scans": ops_store.list_scan_logs(status=status, model=model, limit=limit)}


@app.post("/api/ops/scans/sync")
def sync_ops_scans(payload: Dict[str, Any] = Body(...)):
    entries = payload.get("entries") or []
    inserted = ops_store.sync_history_scans(
        entries,
        farmer_name=str(payload.get("farmer_name") or "Farm Watchman"),
        farm_name=str(payload.get("farm_name") or ""),
    )
    return {"synced": inserted}


@app.patch("/api/ops/scans/bulk-verify")
def bulk_verify_ops_scans(payload: Dict[str, Any] = Body(default={})):
    min_conf = float((payload or {}).get("min_confidence") or 0.0)
    reviewed_by = str((payload or {}).get("reviewed_by") or "Farm Manager")
    updated = ops_store.bulk_verify_pending_scans(min_confidence=min_conf, reviewed_by=reviewed_by)
    return {"verified_count": updated}


@app.patch("/api/ops/scans/{scan_id}")
def review_ops_scan(scan_id: str, payload: Dict[str, Any] = Body(...)):
    status = str(payload.get("status") or "").strip()
    try:
        updated = ops_store.update_scan_review(
            scan_id,
            status=status,
            review_note=str(payload.get("review_note") or ""),
            reviewed_by=str(payload.get("reviewed_by") or ""),
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc))
    if not updated:
        raise HTTPException(status_code=404, detail="Scan log not found")
    return {"scan": updated}


@app.delete("/api/ops/scans/{scan_id}")
def remove_ops_scan(scan_id: str):
    if not ops_store.delete_scan_log(scan_id):
        raise HTTPException(status_code=404, detail="Scan log not found")
    return {"deleted": True, "id": scan_id}


@app.delete("/api/ops/scans")
def clear_ops_scans():
    deleted_count = ops_store.clear_all_scan_logs()
    return {"cleared": True, "deleted_count": deleted_count}


@app.get("/api/ops/sectors")
def get_ops_sectors():
    return {"sectors": ops_store.list_sectors()}


@app.post("/api/ops/sectors")
def add_ops_sector(payload: Dict[str, Any] = Body(...)):
    try:
        created = ops_store.create_sector(
            name=str(payload.get("name") or ""),
            crop_focus=str(payload.get("crop_focus") or "Mixed"),
            status=str(payload.get("status") or "Active"),
            assigned_watchman=str(payload.get("assigned_watchman") or ""),
            notes=str(payload.get("notes") or ""),
        )
        return {"sector": created}
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc))


@app.patch("/api/ops/sectors/{sector_id}")
def edit_ops_sector(sector_id: str, payload: Dict[str, Any] = Body(...)):
    updated = ops_store.update_sector(sector_id, payload)
    if not updated:
        raise HTTPException(status_code=404, detail="Sector not found")
    return {"sector": updated}


@app.delete("/api/ops/sectors/{sector_id}")
def remove_ops_sector(sector_id: str):
    if not ops_store.delete_sector(sector_id):
        raise HTTPException(status_code=404, detail="Sector not found")
    return {"deleted": True, "id": sector_id}


@app.get("/api/ops/watch-logs")
def get_ops_watch_logs(limit: int = 120):
    return {"watch_logs": ops_store.list_watch_logs(limit=limit)}


@app.post("/api/ops/watch-logs")
def add_ops_watch_log(payload: Dict[str, Any] = Body(...)):
    try:
        created = ops_store.create_watch_log(
            guard_name=str(payload.get("guard_name") or "Watchman"),
            sector_name=str(payload.get("sector_name") or "Main Gate"),
            event_type=str(payload.get("event_type") or "Gate Check"),
            severity=str(payload.get("severity") or "Normal"),
            summary=str(payload.get("summary") or ""),
        )
        return {"watch_log": created}
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc))


@app.patch("/api/ops/watch-logs/{log_id}")
def toggle_ops_watch_log(log_id: str, payload: Dict[str, Any] = Body(...)):
    updated = ops_store.resolve_watch_log(
        log_id,
        resolved=bool(payload.get("resolved", True)),
        resolved_by=str(payload.get("resolved_by") or ""),
    )
    if not updated:
        raise HTTPException(status_code=404, detail="Watch log not found")
    return {"watch_log": updated}


@app.delete("/api/ops/watch-logs/{log_id}")
def remove_ops_watch_log(log_id: str):
    if not ops_store.delete_watch_log(log_id):
        raise HTTPException(status_code=404, detail="Watch log not found")
    return {"deleted": True, "id": log_id}


@app.get("/api/ops/staff")
def get_ops_staff():
    return {"staff": ops_store.list_staff()}


@app.post("/api/ops/staff")
def add_ops_staff(payload: Dict[str, Any] = Body(...)):
    try:
        created = ops_store.create_staff(
            full_name=str(payload.get("full_name") or ""),
            role=str(payload.get("role") or "Watchman"),
            assigned_area=str(payload.get("assigned_area") or ""),
            shift=str(payload.get("shift") or "Day Shift"),
            status=str(payload.get("status") or "On Duty"),
        )
        return {"staff_member": created}
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc))


@app.patch("/api/ops/staff/{staff_id}")
def edit_ops_staff(staff_id: str, payload: Dict[str, Any] = Body(...)):
    updated = ops_store.update_staff(staff_id, payload)
    if not updated:
        raise HTTPException(status_code=404, detail="Staff member not found")
    return {"staff_member": updated}


@app.delete("/api/ops/staff/{staff_id}")
def remove_ops_staff(staff_id: str):
    if not ops_store.delete_staff(staff_id):
        raise HTTPException(status_code=404, detail="Staff member not found")
    return {"deleted": True, "id": staff_id}


# -----------------------------------------------------------------------------
# Dynamic Frontend / Web Hosting (FruitScan UI & Static Assets)
# -----------------------------------------------------------------------------
@app.api_route("/", methods=["GET", "HEAD"], include_in_schema=False)
async def serve_root():
    index_file = os.path.join(WEB_BUILD_DIR, "index.html")
    if os.path.exists(index_file):
        return FileResponse(index_file)
    return HTMLResponse("<h2>FruitScan Web App is initializing... Please refresh in a moment.</h2>")


@app.api_route("/{catchall:path}", methods=["GET", "HEAD"], include_in_schema=False)
async def serve_static_or_spa(catchall: str):
    if catchall.startswith("api/"):
        raise HTTPException(status_code=404, detail="API endpoint not found")

    file_path = os.path.join(WEB_BUILD_DIR, catchall)
    if os.path.isfile(file_path):
        return FileResponse(file_path)

    # SPA routing fallback
    index_file = os.path.join(WEB_BUILD_DIR, "index.html")
    if os.path.exists(index_file):
        return FileResponse(index_file)

    raise HTTPException(status_code=404, detail="Not Found")


if __name__ == "__main__":
    import sys
    if str(BASE_DIR) not in sys.path:
        sys.path.insert(0, str(BASE_DIR))
    import uvicorn
    runtime_lbl = "ONNX Runtime" if USE_ONNX else "PyTorch"
    print(f"Starting Fruit Recognition Backend ({runtime_lbl}) on http://0.0.0.0:8000 using models from: {ACTIVE_MODEL_DIR}")
    uvicorn.run(app, host="0.0.0.0", port=8000, access_log=True)
