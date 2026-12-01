import os
import sys
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(BASE_DIR))

from fastapi.testclient import TestClient
from backend.server import app

client = TestClient(app)

def test_endpoints():
    print("Testing GET / ...")
    res = client.get("/")
    assert res.status_code == 200, f"Root returned {res.status_code}"
    assert "FRUITSCAN" in res.text, "Root HTML missing FRUITSCAN brand"
    assert "detectionCanvas" in res.text, "Root HTML missing detectionCanvas"
    print("✓ GET / returned 200 with FruitScan HTML!")

    print("Testing GET /style.css ...")
    res_css = client.get("/style.css")
    assert res_css.status_code == 200, f"style.css returned {res_css.status_code}"
    assert "--color-lime" in res_css.text, "style.css missing brand palette"
    print("✓ GET /style.css returned 200!")

    print("Testing GET /app.js ...")
    res_js = client.get("/app.js")
    assert res_js.status_code == 200, f"app.js returned {res_js.status_code}"
    assert "runDetection" in res_js.text, "app.js missing runDetection function"
    print("✓ GET /app.js returned 200!")

    print("Testing GET /api/health ...")
    res_health = client.get("/api/health")
    assert res_health.status_code == 200
    data = res_health.json()
    print("✓ Health check:", data["status"], f"({data['models_count']} .pt models found)")

    print("Testing GET /api/models/status ...")
    res_status = client.get("/api/models/status")
    assert res_status.status_code == 200
    status_data = res_status.json()
    print(f"✓ Model status: {status_data['total_available']} / {status_data['total_expected']} available")

    # Test detection on sample image
    sample_img_path = r"C:\Users\User\Desktop\Sample\semangka_jpg.rf.e4d880c10e847389c58fe953a60bb6a6.jpg"
    if os.path.exists(sample_img_path):
        print("Testing POST /api/detect with sample watermelon image...")
        with open(sample_img_path, "rb") as f:
            res_detect = client.post(
                "/api/detect",
                files={"image": ("sample.jpg", f, "image/jpeg")},
                data={"model": "resnet50", "threshold": "0.45"}
            )
        assert res_detect.status_code == 200, f"Detection failed: {res_detect.text}"
        det_data = res_detect.json()
        print(f"✓ Detection successful! Detected {det_data['total_count']} fruits in {det_data['inference_time_ms']} ms")
        for b in det_data["bounding_boxes"]:
            print(f"   -> [{b['fruit_type']}] conf={b['confidence']*100:.1f}% coords=[{b['xmin']}, {b['ymin']}, {b['xmax']}, {b['ymax']}]")

    print("\nALL SYSTEM VERIFICATIONS PASSED SUCCESSFULLY!")

if __name__ == "__main__":
    test_endpoints()
