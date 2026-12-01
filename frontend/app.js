/**
 * FruitScan – Fruit Recognition & Model Comparison Web Client
 * Pure JavaScript client matching FruitScan Design System & connecting
 * directly to trained PyTorch Faster R-CNN backend models.
 */

const DEFAULT_PROFILE = {
  name: 'Farmer',
  farm: '',
  avatarDataUrl: ''
};

// Global Application State
const state = {
  backendUrl: (window.location.origin.includes('http') && !window.location.origin.includes(':5500') && !window.location.origin.includes(':3000'))
    ? window.location.origin
    : 'http://localhost:8000',
  currentFile: null,
  currentImage: null, // HTMLImageElement
  currentImageBlob: null,
  currentResult: null,
  currentBoxes: [],
  selectedModel: null,
  selectedFilter: 'All',
  selectedHistoryFilter: 'All',
  selectedHistoryDateFilter: 'all',
  selectedEvalModel: 'resnet50',
  inspectedHistoryId: null,
  confidenceThreshold: 0.50,
  fetchedThreshold: null,
  showBoxes: true,
  showLabelConfidence: true,
  theme: 'dark',
  textSize: 'normal',
  highContrast: false,
  speedMode: 'balanced',
  autoSaveHistory: true,
  hoveredBoxIndex: null,
  history: [],
  latestCompareHistoryItems: [],
  modelsStatusData: null,
  profile: { ...DEFAULT_PROFILE },
  comparisonResults: null,
  webcamStream: null,
  currentCameraFacing: 'environment'
};

// Fruit Class Colors & Metadata
const FRUIT_CONFIG = {
  'Watermelon': {
    color: '#22C55E',
    tagClass: 'tag-watermelon',
    cardId: 'cardWatermelon',
    countId: 'countWatermelonNum',
    statusId: 'countWatermelonStatus'
  },
  'Dragon Fruit': {
    color: '#EC4899',
    tagClass: 'tag-dragon',
    cardId: 'cardDragonFruit',
    countId: 'countDragonFruitNum',
    statusId: 'countDragonFruitStatus'
  },
  'Kiwi': {
    color: '#EAB308',
    tagClass: 'tag-kiwi',
    cardId: 'cardKiwi',
    countId: 'countKiwiNum',
    statusId: 'countKiwiStatus'
  },
  'Orange': {
    color: '#F97316',
    tagClass: 'tag-orange',
    cardId: 'cardOrange',
    countId: 'countOrangeNum',
    statusId: 'countOrangeStatus'
  }
};

// Architecture Display Names
const MODEL_NAMES = {
  'mobilenet_v3': 'MobileNetV3',
  'efficientnet_b0': 'EfficientNet-B0',
  'resnet50': 'ResNet50'
};

function formatConfPct(conf, decimals = 1) {
  const rawPct = Math.max(0, Number(conf || 0) * 100);
  const cap = decimals === 0 ? 99 : 99.9;
  return Math.min(cap, rawPct).toFixed(decimals);
}

// -----------------------------------------------------------------------------
// Initialization
// -----------------------------------------------------------------------------
document.addEventListener('DOMContentLoaded', () => {
  document.body.classList.add('dashboard-active');
  loadProfileFromStorage();
  initGreeting();
  loadSavedPreferences();
  loadHistoryFromStorage();
  renderProfileUI();
  setupNavigation();
  setupUploadAndDropzone();
  setupArchitectureButtons();
  setupFilterCapsules();
  setupHistoryFilterCapsules();
  setupCanvasInteractivity();
  setupSettingsHandlers();
  setupEvaluationMetricsUI();
  setupProfileHandlers();
  setupWebcamModal();
  setupComparisonView();

  // Test backend connection and load model status
  checkBackendHealth();
  fetchModelsStatus();
});

// -----------------------------------------------------------------------------
// Greeting & Header
// -----------------------------------------------------------------------------
function initGreeting() {
  const h = new Date().getHours();
  let timeStr = 'Good morning';
  if (h >= 12 && h < 18) timeStr = 'Good afternoon';
  else if (h >= 18) timeStr = 'Good evening';

  const displayName = (state.profile?.name || '').trim() || 'Farmer';
  const el = document.getElementById('greetingEyebrow');
  if (el) el.textContent = `${timeStr}, ${displayName}`;
}

// -----------------------------------------------------------------------------
// Navigation Tabs
// -----------------------------------------------------------------------------
const ROLE_DEFAULT_TAB = {
  watchman: 'dashboard',
  manager: 'mgr-overview',
  admin: 'adm-overview'
};

function switchPortalRole(roleKey, targetTab = null) {
  const role = ROLE_DEFAULT_TAB[roleKey] ? roleKey : 'watchman';
  state.activeRole = role;
  localStorage.setItem('fruitscan_active_role', role);

  document.querySelectorAll('#sidebarRoleSwitcher .role-switch-btn').forEach((btn) => {
    btn.classList.toggle('active', btn.dataset.role === role);
  });

  document.querySelectorAll('.role-nav-menu').forEach((menu) => {
    const isMatch = menu.dataset.roleMenu === role;
    menu.hidden = !isMatch;
    menu.classList.toggle('active', isMatch);
  });

  switchTab(targetTab || ROLE_DEFAULT_TAB[role]);
}

function setupNavigation() {
  const navItems = document.querySelectorAll('.nav-item[data-tab]');

  navItems.forEach(btn => {
    btn.addEventListener('click', () => {
      switchTab(btn.dataset.tab);
    });
  });

  document.querySelectorAll('#sidebarRoleSwitcher .role-switch-btn').forEach((btn) => {
    btn.addEventListener('click', () => {
      switchPortalRole(btn.dataset.role);
    });
  });

  document.getElementById('headerTodayScansBtn')?.addEventListener('click', () => {
    switchTab('history');
  });

  const savedRole = localStorage.getItem('fruitscan_active_role') || 'watchman';
  switchPortalRole(savedRole);
}

const TAB_HEADERS = {
  dashboard: {
    title: 'Fruit Recognition',
    subtitle: 'Recognize and compare fruits across MobileNetV3, EfficientNet-B0, and ResNet50.'
  },
  history: {
    title: 'Scan History',
    subtitle: 'Review past fruit recognition scans, fruit counts, and processing times.'
  },
  metrics: {
    title: 'Model Metrics',
    subtitle: 'Overall comparison and per-fruit evaluation metrics grouped by model.'
  },
  settings: {
    title: 'Settings',
    subtitle: 'Customize theme mode, text size, contrast, and fruit recognition display preferences.'
  },
  profile: {
    title: 'Profile',
    subtitle: 'Manage your operator identity, profile photo, and farm details.'
  },
  'mgr-overview': {
    title: 'Harvest Overview',
    subtitle: 'Monitor total harvest yield, crop quotas, 7-day trends, and approval rate.'
  },
  'mgr-audit': {
    title: 'Batch Review & QC',
    subtitle: 'Inspect Watchman scans, bulk-approve clean batches, flag anomalies, and export CSV.'
  },
  'mgr-targets': {
    title: 'Targets & Quality Alerts',
    subtitle: 'Set daily crop harvest quotas, quality thresholds, and dispatch harvest notes.'
  },
  'adm-overview': {
    title: 'System Overview',
    subtitle: 'Check AI engine status, storage usage, and current system settings at a glance.'
  },
  'adm-config': {
    title: 'Scan Rules & Models',
    subtitle: 'Choose active AI detectors, set default scan rules, and post team announcements.'
  },
  'adm-users': {
    title: 'Team & Access',
    subtitle: 'Add farm workers and managers, assign roles, and control active access.'
  },
  'adm-audit': {
    title: 'AI Models & Scan Logs',
    subtitle: 'Check installed fruit AI files and search, export, or clean up saved scan records.'
  }
};

function switchTab(tabKey) {
  const navItems = document.querySelectorAll('.nav-item[data-tab]');
  const panes = document.querySelectorAll('.tab-pane');
  const greetingEl = document.getElementById('greetingEyebrow');
  const dashChipsEl = document.getElementById('headerDashboardChips');
  const pageTitleEl = document.getElementById('pageTitle');
  const pageSubtitleEl = document.getElementById('pageSubtitle');

  const isDashboard = tabKey === 'dashboard';
  document.body.classList.toggle('dashboard-active', isDashboard);
  if (greetingEl) greetingEl.hidden = !isDashboard;
  if (dashChipsEl) dashChipsEl.hidden = !isDashboard;

  const meta = TAB_HEADERS[tabKey] || TAB_HEADERS.dashboard;
  if (pageTitleEl) pageTitleEl.textContent = meta.title;
  if (pageSubtitleEl) pageSubtitleEl.textContent = meta.subtitle;

  navItems.forEach(b => {
    b.classList.toggle('active', b.dataset.tab === tabKey);
  });

  panes.forEach(p => {
    p.classList.toggle('active', p.id === `tab-${tabKey}`);
  });

  if (tabKey === 'dashboard') {
    initGreeting();
  } else if (tabKey === 'metrics') {
    renderEvaluationMetricsPage(state.selectedEvalModel || 'resnet50');
  } else if (tabKey === 'history') {
    renderHistoryList();
  } else if (tabKey === 'profile') {
    renderProfileUI();
  } else if (tabKey === 'settings') {
    applyDisplayPreferences();
    updateHistoryCounter();
    checkBackendHealth();
  } else if ((tabKey.startsWith('mgr-') || tabKey.startsWith('adm-')) && typeof window.refreshOpsRoleTab === 'function') {
    window.refreshOpsRoleTab(tabKey);
  }
}

// -----------------------------------------------------------------------------
// Upload & Dropzone Handling
// -----------------------------------------------------------------------------
function setupUploadAndDropzone() {
  const dropZone = document.getElementById('dropZone');
  const fileInput = document.getElementById('fileInput');
  const btnBrowseFile = document.getElementById('btnBrowseFile');
  const btnClearPhoto = document.getElementById('btnClearPhoto');
  const btnRunInference = document.getElementById('btnRunInference');

  btnBrowseFile.addEventListener('click', (e) => {
    e.stopPropagation();
    fileInput.click();
  });

  dropZone.addEventListener('click', () => {
    fileInput.click();
  });

  fileInput.addEventListener('change', (e) => {
    if (e.target.files && e.target.files[0]) {
      handleFileSelected(e.target.files[0]);
    }
  });

  // Drag and Drop
  ['dragenter', 'dragover'].forEach(eventName => {
    dropZone.addEventListener(eventName, (e) => {
      e.preventDefault();
      e.stopPropagation();
      dropZone.classList.add('dragover');
    });
  });

  ['dragleave', 'drop'].forEach(eventName => {
    dropZone.addEventListener(eventName, (e) => {
      e.preventDefault();
      e.stopPropagation();
      dropZone.classList.remove('dragover');
    });
  });

  dropZone.addEventListener('drop', (e) => {
    if (e.dataTransfer.files && e.dataTransfer.files[0]) {
      handleFileSelected(e.dataTransfer.files[0]);
    }
  });

  btnClearPhoto.addEventListener('click', () => {
    clearCurrentPhoto();
  });

  btnRunInference.addEventListener('click', () => {
    if (!state.currentImageBlob) {
      showUploadPromptModal();
      return;
    }
    const compareActive = document.getElementById('btnArchModelComparison')?.classList.contains('active');
    if (compareActive) {
      run3WayComparison();
      return;
    }
    if (!state.selectedModel) {
      showUploadPromptModal('Please select a model (MobileNetV3, EfficientNet-B0, or ResNet50) first.');
      return;
    }
    runDetection(state.currentImageBlob);
  });
}

let _uploadModalFadeTimer = null;
let _uploadModalHideTimer = null;

function showUploadPromptModal(message = 'Upload a photo first') {
  const modal = document.getElementById('uploadPromptModal');
  const titleEl = document.getElementById('uploadPromptTitle');
  if (!modal) return;
  if (titleEl) {
    titleEl.textContent = message;
  }
  if (_uploadModalFadeTimer) clearTimeout(_uploadModalFadeTimer);
  if (_uploadModalHideTimer) clearTimeout(_uploadModalHideTimer);

  modal.classList.remove('hidden', 'fade-out');
  _uploadModalFadeTimer = setTimeout(() => {
    modal.classList.add('fade-out');
    _uploadModalHideTimer = setTimeout(() => {
      modal.classList.add('hidden');
      modal.classList.remove('fade-out');
    }, 360);
  }, 1600);
}

function hideUploadPromptModal() {
  if (_uploadModalFadeTimer) clearTimeout(_uploadModalFadeTimer);
  if (_uploadModalHideTimer) clearTimeout(_uploadModalHideTimer);
  const modal = document.getElementById('uploadPromptModal');
  if (modal) {
    modal.classList.add('hidden');
    modal.classList.remove('fade-out');
  }
}

function handleFileSelected(file) {
  if (!file.type.startsWith('image/')) {
    showToast('Please select a valid image file (JPG, PNG, WEBP).', 'error');
    return;
  }

  state.currentFile = file;
  state.currentImageBlob = file;
  state.comparisonResults = null;
  document.getElementById('inlineComparisonSection')?.classList.add('hidden');

  const reader = new FileReader();
  reader.onload = (e) => {
    const img = new Image();
    img.onload = () => {
      state.currentImage = img;
      state.currentResult = null;
      state.currentBoxes = [];
      displayLoadedImage();
      resetFruitCountsAndTable();
      const compareActive = document.getElementById('btnArchModelComparison')?.classList.contains('active');
      const summary = document.getElementById('detectedCountSummary');
      if (summary) {
        if (compareActive) summary.textContent = 'Compare All 3 ready — click Detect';
        else if (state.selectedModel) summary.textContent = `${MODEL_NAMES[state.selectedModel]} ready — click Detect`;
        else summary.textContent = 'Select a model and click Detect';
      }
      showToast('Photo loaded. Click Detect to analyze.', 'info');
    };
    img.src = e.target.result;
  };
  reader.readAsDataURL(file);
}

function displayLoadedImage() {
  hideUploadPromptModal();
  document.getElementById('dropZone').classList.add('hidden');
  document.getElementById('canvasContainer').classList.remove('hidden');

  renderCanvas();
  requestAnimationFrame(() => renderCanvas());
}

function clearCurrentPhoto() {
  hideUploadPromptModal();
  state.currentFile = null;
  state.currentImage = null;
  state.currentImageBlob = null;
  state.currentResult = null;
  state.currentBoxes = [];
  state.comparisonResults = null;
  state.hoveredBoxIndex = null;
  state.selectedModel = null;

  document.querySelectorAll('.arch-btn').forEach(b => b.classList.remove('active'));
  document.getElementById('btnArchModelComparison')?.classList.remove('active');
  document.getElementById('dropZone').classList.remove('hidden');
  document.getElementById('canvasContainer').classList.add('hidden');
  document.getElementById('inlineComparisonSection')?.classList.add('hidden');
  document.getElementById('fileInput').value = '';

  resetFruitCountsAndTable();
}

// -----------------------------------------------------------------------------
// Architecture & Filter Controls
// -----------------------------------------------------------------------------
function selectArchitectureGroup(model, skipNetworkIfCached = false) {
  hideUploadPromptModal();
  const archButtons = document.querySelectorAll('.arch-btn');
  const btnArchCompare = document.getElementById('btnArchModelComparison');
  const runBtnText = document.getElementById('runInferenceBtnText');

  archButtons.forEach(b => {
    b.classList.toggle('active', b.dataset.model === model);
  });
  if (btnArchCompare) {
    btnArchCompare.classList.remove('active');
  }
  state.selectedModel = model;

  if (runBtnText) {
    runBtnText.textContent = 'Detect';
  }

  document.querySelectorAll('.model-compare-card[data-compare-arch]').forEach(card => {
    card.classList.toggle('active', card.dataset.compareArch === model);
  });

  // If this image already has 3-group comparison results, switch Dashboard view immediately to the selected group
  const cached = state.comparisonResults?.models?.[model];
  if (skipNetworkIfCached && cached) {
    applyDetectionResultToDashboard(cached);
    showToast(`Showing ${MODEL_NAMES[model] || model} group (${cached.total_count} detected in ${cached.inference_time_ms} ms)`, 'info');
    return;
  }

  const summary = document.getElementById('detectedCountSummary');
  if (summary) {
    summary.textContent = state.currentImageBlob
      ? `${MODEL_NAMES[model] || model} ready — click Detect`
      : `${MODEL_NAMES[model] || model} selected`;
  }
}

function setupArchitectureButtons() {
  document.querySelectorAll('.arch-btn').forEach(btn => {
    btn.addEventListener('click', () => {
      selectArchitectureGroup(btn.dataset.model, true);
    });
  });
}

function boxMatchesActiveFilters(box) {
  if (!box) return false;
  const matchFruit = state.selectedFilter === 'All' ||
    box.fruit_type.toLowerCase().includes(state.selectedFilter.toLowerCase());
  const activeThreshold = typeof state.fetchedThreshold === 'number'
    ? state.fetchedThreshold
    : state.confidenceThreshold;
  const conf = Number(box.confidence || 0);
  return matchFruit && conf >= (activeThreshold - 1e-6);
}

function setupFilterCapsules() {
  const dropdown = document.getElementById('targetFruitDropdown');
  const trigger = document.getElementById('targetFruitTrigger');
  const menu = document.getElementById('targetFruitMenu');
  const triggerText = document.getElementById('targetFruitTriggerText');
  const triggerDot = document.getElementById('targetFruitTriggerDot');

  const threshDropdown = document.getElementById('confidenceThresholdDropdown');
  const threshTrigger = document.getElementById('confidenceThresholdTrigger');
  const threshMenu = document.getElementById('confidenceThresholdMenu');
  const threshText = document.getElementById('confidenceThresholdTriggerText');

  const setFruitOpen = (isOpen) => {
    if (!dropdown || !trigger || !menu) return;
    if (isOpen) setThreshOpen(false);
    dropdown.classList.toggle('open', isOpen);
    trigger.setAttribute('aria-expanded', isOpen ? 'true' : 'false');
    menu.hidden = !isOpen;
  };

  const setThreshOpen = (isOpen) => {
    if (!threshDropdown || !threshTrigger || !threshMenu) return;
    if (isOpen && dropdown && trigger && menu) {
      dropdown.classList.remove('open');
      trigger.setAttribute('aria-expanded', 'false');
      menu.hidden = true;
    }
    threshDropdown.classList.toggle('open', isOpen);
    threshTrigger.setAttribute('aria-expanded', isOpen ? 'true' : 'false');
    threshMenu.hidden = !isOpen;
  };

  if (dropdown && trigger && menu) {
    const dotClassMap = {
      'Watermelon': 'fruit-dot-watermelon',
      'Dragon Fruit': 'fruit-dot-dragon',
      'Kiwi': 'fruit-dot-kiwi',
      'Orange': 'fruit-dot-orange',
    };

    const labelMap = {
      'All': 'All Fruits',
      'Watermelon': 'Watermelon',
      'Dragon Fruit': 'Dragon Fruit',
      'Kiwi': 'Kiwi',
      'Orange': 'Orange',
    };

    const syncSelectionUI = (filterVal) => {
      const val = filterVal || 'All';
      dropdown.setAttribute('data-fruit', val);
      if (triggerText) {
        triggerText.textContent = labelMap[val] || val;
      }
      if (triggerDot) {
        const dotCls = dotClassMap[val];
        triggerDot.hidden = !dotCls;
        triggerDot.className = dotCls ? `fruit-dot ${dotCls}` : 'fruit-dot';
      }
      menu.querySelectorAll('.fruit-option').forEach((opt) => {
        const isActive = opt.dataset.filter === val;
        opt.classList.toggle('active', isActive);
        opt.setAttribute('aria-selected', isActive ? 'true' : 'false');
      });
    };

    trigger.addEventListener('click', (e) => {
      e.stopPropagation();
      setFruitOpen(menu.hidden);
    });

    menu.querySelectorAll('.fruit-option').forEach((opt) => {
      opt.addEventListener('click', (e) => {
        e.stopPropagation();
        const nextFilter = opt.dataset.filter || 'All';
        state.selectedFilter = nextFilter;
        syncSelectionUI(nextFilter);
        setFruitOpen(false);
        refreshFilteredDashboardView();
      });
    });

    syncSelectionUI(state.selectedFilter || 'All');
  }

  if (threshDropdown && threshTrigger && threshMenu) {
    const syncThreshUI = (val) => {
      syncThresholdControlsUI(val);
    };

    threshTrigger.addEventListener('click', (e) => {
      e.stopPropagation();
      setThreshOpen(threshMenu.hidden);
    });

    threshMenu.querySelectorAll('.threshold-option').forEach((opt) => {
      opt.addEventListener('click', (e) => {
        e.stopPropagation();
        const nextVal = parseFloat(opt.dataset.threshold);
        if (!Number.isNaN(nextVal)) {
          state.confidenceThreshold = nextVal;
          localStorage.setItem('fruitscan_confidence_threshold', nextVal.toString());
          syncThreshUI(nextVal);
        }
        setThreshOpen(false);
      });
    });

    syncThreshUI(state.confidenceThreshold);
  }

  document.addEventListener('click', (e) => {
    if (dropdown && !dropdown.contains(e.target)) {
      setFruitOpen(false);
    }
    if (threshDropdown && !threshDropdown.contains(e.target)) {
      setThreshOpen(false);
    }
  });

  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape') {
      if (menu && !menu.hidden) {
        setFruitOpen(false);
        trigger?.focus();
      }
      if (threshMenu && !threshMenu.hidden) {
        setThreshOpen(false);
        threshTrigger?.focus();
      }
    }
  });
}

function setupHistoryFilterCapsules() {
  const fruitDropdown = document.getElementById('historyFruitDropdown');
  const fruitTrigger = document.getElementById('historyFruitTrigger');
  const fruitMenu = document.getElementById('historyFruitMenu');
  const fruitText = document.getElementById('historyFruitTriggerText');
  const fruitDot = document.getElementById('historyFruitTriggerDot');

  const dateDropdown = document.getElementById('historyDateDropdown');
  const dateTrigger = document.getElementById('historyDateTrigger');
  const dateMenu = document.getElementById('historyDateMenu');
  const dateText = document.getElementById('historyDateTriggerText');

  const setFruitOpen = (isOpen) => {
    if (!fruitDropdown || !fruitTrigger || !fruitMenu) return;
    if (isOpen && dateDropdown && dateTrigger && dateMenu) {
      dateDropdown.classList.remove('open');
      dateTrigger.setAttribute('aria-expanded', 'false');
      dateMenu.hidden = true;
    }
    fruitDropdown.classList.toggle('open', isOpen);
    fruitTrigger.setAttribute('aria-expanded', isOpen ? 'true' : 'false');
    fruitMenu.hidden = !isOpen;
  };

  const setDateOpen = (isOpen) => {
    if (!dateDropdown || !dateTrigger || !dateMenu) return;
    if (isOpen && fruitDropdown && fruitTrigger && fruitMenu) {
      fruitDropdown.classList.remove('open');
      fruitTrigger.setAttribute('aria-expanded', 'false');
      fruitMenu.hidden = true;
    }
    dateDropdown.classList.toggle('open', isOpen);
    dateTrigger.setAttribute('aria-expanded', isOpen ? 'true' : 'false');
    dateMenu.hidden = !isOpen;
  };

  if (fruitDropdown && fruitTrigger && fruitMenu) {
    const dotClassMap = {
      'Watermelon': 'fruit-dot-watermelon',
      'Dragon Fruit': 'fruit-dot-dragon',
      'Kiwi': 'fruit-dot-kiwi',
      'Orange': 'fruit-dot-orange',
    };
    const labelMap = {
      'All': 'All Fruits',
      'Watermelon': 'Watermelon',
      'Dragon Fruit': 'Dragon Fruit',
      'Kiwi': 'Kiwi',
      'Orange': 'Orange',
    };

    const syncFruitUI = (val) => {
      const fVal = val || 'All';
      fruitDropdown.setAttribute('data-fruit', fVal);
      if (fruitText) fruitText.textContent = labelMap[fVal] || fVal;
      if (fruitDot) {
        const cls = dotClassMap[fVal];
        fruitDot.hidden = !cls;
        fruitDot.className = cls ? `fruit-dot ${cls}` : 'fruit-dot';
      }
      fruitMenu.querySelectorAll('.fruit-option').forEach(opt => {
        const isActive = opt.dataset.historyFilter === fVal;
        opt.classList.toggle('active', isActive);
        opt.setAttribute('aria-selected', isActive ? 'true' : 'false');
      });
    };

    fruitTrigger.addEventListener('click', (e) => {
      e.stopPropagation();
      setFruitOpen(fruitMenu.hidden);
    });

    fruitMenu.querySelectorAll('.fruit-option').forEach(opt => {
      opt.addEventListener('click', (e) => {
        e.stopPropagation();
        const nextVal = opt.dataset.historyFilter || 'All';
        state.selectedHistoryFilter = nextVal;
        syncFruitUI(nextVal);
        setFruitOpen(false);
        renderHistoryList();
      });
    });

    syncFruitUI(state.selectedHistoryFilter || 'All');
  }

  if (dateDropdown && dateTrigger && dateMenu) {
    const dateLabels = {
      'all': 'All Dates',
      'today': 'Today',
      'yesterday': 'Yesterday',
      'last7': 'Last 7 Days',
      'month': 'This Month',
    };

    const syncDateUI = (val) => {
      const dVal = val || 'all';
      dateDropdown.setAttribute('data-date-filter', dVal);
      if (dateText) dateText.textContent = dateLabels[dVal] || 'All Dates';
      dateMenu.querySelectorAll('.history-date-option').forEach(opt => {
        const isActive = opt.dataset.dateFilter === dVal;
        opt.classList.toggle('active', isActive);
        opt.setAttribute('aria-selected', isActive ? 'true' : 'false');
      });
    };

    dateTrigger.addEventListener('click', (e) => {
      e.stopPropagation();
      setDateOpen(dateMenu.hidden);
    });

    dateMenu.querySelectorAll('.history-date-option').forEach(opt => {
      opt.addEventListener('click', (e) => {
        e.stopPropagation();
        const nextDate = opt.dataset.dateFilter || 'all';
        state.selectedHistoryDateFilter = nextDate;
        syncDateUI(nextDate);
        setDateOpen(false);
        renderHistoryList();
      });
    });

    syncDateUI(state.selectedHistoryDateFilter || 'all');
  }

  document.addEventListener('click', (e) => {
    if (fruitDropdown && !fruitDropdown.contains(e.target)) setFruitOpen(false);
    if (dateDropdown && !dateDropdown.contains(e.target)) setDateOpen(false);
  });

  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape') {
      if (fruitMenu && !fruitMenu.hidden) {
        setFruitOpen(false);
        fruitTrigger?.focus();
      }
      if (dateMenu && !dateMenu.hidden) {
        setDateOpen(false);
        dateTrigger?.focus();
      }
    }
  });
}

// -----------------------------------------------------------------------------
// Fast API Inference Execution
// -----------------------------------------------------------------------------
async function runDetection(fileBlob) {
  if (!fileBlob) {
    showUploadPromptModal();
    return;
  }
  if (!state.selectedModel) {
    showUploadPromptModal('Please select a model (MobileNetV3, EfficientNet-B0, or ResNet50) first.');
    return;
  }
  const scannerBar = document.getElementById('scannerBar');
  const summaryLabel = document.getElementById('detectedCountSummary');
  const runBtn = document.getElementById('btnRunInference');

  scannerBar.classList.remove('hidden');
  if (summaryLabel) {
    summaryLabel.textContent = `Analyzing with ${MODEL_NAMES[state.selectedModel]}...`;
  }
  if (runBtn) {
    runBtn.disabled = true;
    runBtn.style.opacity = '0.6';
  }

  const formData = new FormData();
  formData.append('image', fileBlob, fileBlob.name || 'image.jpg');
  formData.append('model', state.selectedModel);
  formData.append('threshold', state.confidenceThreshold.toString());
  formData.append('speed_mode', state.speedMode || 'balanced');
  if (state.profile?.name) formData.append('farmer_name', state.profile.name);
  if (state.profile?.farm) formData.append('farm_name', state.profile.farm);
  if (state.selectedFilter && state.selectedFilter !== 'All') {
    formData.append('fruit', state.selectedFilter);
  }

  try {
    const url = `${state.backendUrl}/api/detect`;
    const response = await fetch(url, {
      method: 'POST',
      body: formData
    });

    if (!response.ok) {
      const errData = await response.json().catch(() => ({}));
      throw new Error(errData.detail || `Server error (${response.status})`);
    }

    const result = await response.json();
    state.fetchedThreshold = state.confidenceThreshold;
    applyDetectionResultToDashboard(result);

    // Save to history when auto-save is enabled
    if (state.autoSaveHistory !== false) {
      saveScanToHistory(result);
    }
    if (typeof window.refreshOpsRoleTab === 'function') {
      window.refreshOpsRoleTab();
    }

    if ((result.total_count || 0) === 0) {
      showToast(
        result.encounter_message || 'No supported fruit detected — image appears to be non-fruit or an unsupported fruit.',
        'warning'
      );
    } else {
      showToast(`Detected ${result.total_count} fruits in ${result.inference_time_ms} ms (${MODEL_NAMES[state.selectedModel]})`, 'success');
    }
  } catch (err) {
    console.error('Detection error:', err);
    showToast(`Detection failed: ${err.message}`, 'error');
  } finally {
    scannerBar.classList.add('hidden');
    if (runBtn) {
      runBtn.disabled = false;
      runBtn.style.opacity = '1';
    }
  }
}

// -----------------------------------------------------------------------------
// Interactive Bounding Box Canvas Renderer
// -----------------------------------------------------------------------------
function setupCanvasInteractivity() {
  const canvas = document.getElementById('detectionCanvas');
  const btnToggleBoxes = document.getElementById('btnToggleBoxes');
  const boxesToggleText = document.getElementById('boxesToggleText');

  btnToggleBoxes.addEventListener('click', () => {
    state.showBoxes = !state.showBoxes;
    btnToggleBoxes.classList.toggle('active', state.showBoxes);
    boxesToggleText.textContent = state.showBoxes ? 'Boxes ON' : 'Boxes OFF';
    const chk = document.getElementById('settingShowBoxes');
    if (chk) chk.checked = state.showBoxes;
    localStorage.setItem('fruitscan_show_boxes', state.showBoxes.toString());
    renderCanvas();
  });

  // Canvas Mouse Move for Hover Detection
  canvas.addEventListener('mousemove', (e) => {
    if (!state.currentImage || !state.currentBoxes.length || !state.showBoxes) return;

    const rect = canvas.getBoundingClientRect();
    const mouseX = e.clientX - rect.left;
    const mouseY = e.clientY - rect.top;

    // Scale coordinates to canvas space
    const canvasX = (mouseX / rect.width) * canvas.width;
    const canvasY = (mouseY / rect.height) * canvas.height;

    const hovered = findHoveredBox(canvasX, canvasY);
    if (hovered !== state.hoveredBoxIndex) {
      state.hoveredBoxIndex = hovered;
      renderCanvas();
      highlightTableRow(hovered);
    }
  });

  canvas.addEventListener('mouseleave', () => {
    if (state.hoveredBoxIndex !== null) {
      state.hoveredBoxIndex = null;
      renderCanvas();
      highlightTableRow(null);
    }
  });
}

function findHoveredBox(cx, cy) {
  if (!state.currentBoxes || !state.currentBoxes.length) return null;

  const w = state.canvasRenderInfo ? state.canvasRenderInfo.drawW : 1;
  const h = state.canvasRenderInfo ? state.canvasRenderInfo.drawH : 1;
  const ox = state.canvasRenderInfo ? state.canvasRenderInfo.offsetX : 0;
  const oy = state.canvasRenderInfo ? state.canvasRenderInfo.offsetY : 0;

  // Search in reverse so top-most rendered box is checked first
  for (let i = state.currentBoxes.length - 1; i >= 0; i--) {
    const b = state.currentBoxes[i];
    if (!boxMatchesActiveFilters(b)) {
      continue;
    }

    const bx = ox + b.xmin * w;
    const by = oy + b.ymin * h;
    const bw = (b.xmax - b.xmin) * w;
    const bh = (b.ymax - b.ymin) * h;

    if (cx >= bx && cx <= bx + bw && cy >= by && cy <= by + bh) {
      return b.index;
    }
  }
  return null;
}

function renderCanvas() {
  const canvas = document.getElementById('detectionCanvas');
  const ctx = canvas.getContext('2d');
  if (!canvas || !ctx) return;

  if (!state.currentImage) {
    ctx.clearRect(0, 0, canvas.width, canvas.height);
    return;
  }

  const img = state.currentImage;
  const stage = document.getElementById('canvasStage');
  const dpr = window.devicePixelRatio || 1;

  const displayWidth = stage.clientWidth || 640;
  const displayHeight = stage.clientHeight || 480;
  const targetW = Math.round(displayWidth * dpr);
  const targetH = Math.round(displayHeight * dpr);

  if (canvas.width !== targetW || canvas.height !== targetH) {
    canvas.width = targetW;
    canvas.height = targetH;
    canvas.style.width = `${displayWidth}px`;
    canvas.style.height = `${displayHeight}px`;
  }

  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  ctx.clearRect(0, 0, displayWidth, displayHeight);

  // Retain natural dimensions when smaller than container; fit proportionally inside fixed container when larger
  const fitScale = Math.min(1, displayWidth / img.width, displayHeight / img.height);
  const drawW = Math.round(img.width * fitScale);
  const drawH = Math.round(img.height * fitScale);
  const offsetX = Math.round((displayWidth - drawW) / 2);
  const offsetY = Math.round((displayHeight - drawH) / 2);

  state.canvasRenderInfo = { drawW, drawH, offsetX, offsetY };

  // Draw background image
  ctx.drawImage(img, offsetX, offsetY, drawW, drawH);

  // Draw Bounding Boxes
  if (state.showBoxes && state.currentBoxes && state.currentBoxes.length > 0) {
    state.currentBoxes.forEach(box => {
      if (!boxMatchesActiveFilters(box)) return;

      const isHovered = box.index === state.hoveredBoxIndex;
      const conf = FRUIT_CONFIG[box.fruit_type] || { color: '#BEF264' };
      const baseColor = conf.color;

      const bx = offsetX + box.xmin * drawW;
      const by = offsetY + box.ymin * drawH;
      const bw = (box.xmax - box.xmin) * drawW;
      const bh = (box.ymax - box.ymin) * drawH;

      ctx.save();

      // Shaded fruit fill
      ctx.fillStyle = hexToRgba(baseColor, isHovered ? 0.28 : 0.12);
      ctx.fillRect(bx, by, bw, bh);

      // Box border with glow
      ctx.strokeStyle = baseColor;
      ctx.lineWidth = isHovered ? 3.5 : 2.2;
      if (isHovered) {
        ctx.shadowColor = baseColor;
        ctx.shadowBlur = 14;
      }
      ctx.strokeRect(bx, by, bw, bh);

      // Label Pill: index, fruit name, optional confidence (no emoji)
      const labelText = state.showLabelConfidence
        ? `#${box.index} ${box.fruit_type} ${formatConfPct(box.confidence)}%`
        : `#${box.index} ${box.fruit_type}`;
      ctx.font = 'bold 11px -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif';
      const textMetrics = ctx.measureText(labelText);
      const pillW = textMetrics.width + 16;
      const pillH = 22;

      let pillX = bx;
      let pillY = by - pillH - 4;
      if (pillY < offsetY) {
        pillY = by + 4; // place inside if overflowing top
      }

      // Draw rounded pill background
      ctx.shadowBlur = 6;
      ctx.shadowColor = 'rgba(0, 0, 0, 0.6)';
      drawRoundedRect(ctx, pillX, pillY, pillW, pillH, 5, 'rgba(9, 13, 22, 0.94)', baseColor, 1.2);

      // Draw label text
      ctx.shadowBlur = 0;
      ctx.fillStyle = '#FFFFFF';
      ctx.fillText(labelText, pillX + 8, pillY + 15);

      ctx.restore();
    });
  }
}

function drawRoundedRect(ctx, x, y, width, height, radius, fill, stroke, strokeWidth) {
  ctx.beginPath();
  ctx.moveTo(x + radius, y);
  ctx.lineTo(x + width - radius, y);
  ctx.quadraticCurveTo(x + width, y, x + width, y + radius);
  ctx.lineTo(x + width, y + height - radius);
  ctx.quadraticCurveTo(x + width, y + height, x + width - radius, y + height);
  ctx.lineTo(x + radius, y + height);
  ctx.quadraticCurveTo(x, y + height, x, y + height - radius);
  ctx.lineTo(x, y + radius);
  ctx.quadraticCurveTo(x, y, x + radius, y);
  ctx.closePath();

  if (fill) {
    ctx.fillStyle = fill;
    ctx.fill();
  }
  if (stroke) {
    ctx.strokeStyle = stroke;
    ctx.lineWidth = strokeWidth || 1;
    ctx.stroke();
  }
}

function hexToRgba(hex, alpha) {
  const r = parseInt(hex.slice(1, 3), 16);
  const g = parseInt(hex.slice(3, 5), 16);
  const b = parseInt(hex.slice(5, 7), 16);
  return `rgba(${r}, ${g}, ${b}, ${alpha})`;
}

// -----------------------------------------------------------------------------
// Results & Fruit Counters
// -----------------------------------------------------------------------------
function updateMetrics(result) {
  document.getElementById('metricTotalCount').textContent = result.total_count || 0;
  document.getElementById('metricAvgConf').textContent = `${formatConfPct(result.overall_confidence)}%`;
  document.getElementById('metricLatency').textContent = `${result.inference_time_ms || 0} ms`;

  const summary = document.getElementById('detectedCountSummary');
  if (summary) {
    const mName = MODEL_NAMES[result.model || state.selectedModel] || 'Model';
    summary.textContent = `${result.total_count || 0} detected (${mName})`;
  }
}

function updateFruitCounters(result) {
  // Reset all 4 fruit cards first
  Object.keys(FRUIT_CONFIG).forEach(fruitKey => {
    const conf = FRUIT_CONFIG[fruitKey];
    const cardEl = document.getElementById(conf.cardId);
    const countEl = document.getElementById(conf.countId);
    const statusEl = document.getElementById(conf.statusId);

    if (cardEl && countEl) {
      cardEl.classList.remove('has-count');
      countEl.textContent = '0';
    }
    if (statusEl) {
      statusEl.textContent = '0 detected';
    }
  });

  // Tally counts from category breakdown or boxes
  const catCounts = {};
  if (result.categories && result.categories.length > 0) {
    result.categories.forEach(cat => {
      catCounts[cat.fruit_type] = cat.count;
    });
  } else if (result.bounding_boxes) {
    result.bounding_boxes.forEach(b => {
      catCounts[b.fruit_type] = (catCounts[b.fruit_type] || 0) + 1;
    });
  }

  // Populate UI counters
  Object.keys(catCounts).forEach(fruitType => {
    const count = catCounts[fruitType];
    const conf = FRUIT_CONFIG[fruitType];
    if (conf && count > 0) {
      const cardEl = document.getElementById(conf.cardId);
      const countEl = document.getElementById(conf.countId);
      const statusEl = document.getElementById(conf.statusId);

      if (cardEl) cardEl.classList.add('has-count');
      if (countEl) countEl.textContent = count.toString();
      if (statusEl) statusEl.textContent = `${count} detected`;
    }
  });
}

function renderResultsTable(boxes) {
  const tbody = document.getElementById('detectionTableBody');
  const countBadge = document.getElementById('tableCountBadge');

  if (!boxes || boxes.length === 0) {
    const shownThresh = typeof state.fetchedThreshold === 'number' ? state.fetchedThreshold : state.confidenceThreshold;
    const rawCount = (state.currentBoxes || []).length;
    const msg = state.currentResult
      ? (rawCount > 0
          ? `Detected ${rawCount} supported fruit(s), hidden by active filter (${state.selectedFilter !== 'All' ? state.selectedFilter + ' · ' : ''}Threshold &ge; ${(shownThresh * 100).toFixed(0)}%).`
          : (state.selectedFilter && state.selectedFilter !== 'All'
              ? `No ${state.selectedFilter} detected in this photo. Switch to All Fruits or try another image.`
              : `No supported fruit detected &mdash; photo may be non-fruit or unsupported (Supported: Watermelon, Dragon Fruit, Kiwi, Orange).`))
      : `No fruits detected in current image with confidence &ge; ${(shownThresh * 100).toFixed(0)}%.`;
    tbody.innerHTML = `
      <tr class="empty-row">
        <td colspan="3" class="text-center text-muted">${msg}</td>
      </tr>
    `;
    if (countBadge) countBadge.textContent = state.currentResult && rawCount === 0 ? 'Not Supported / 0' : '0 Boxes Found';
    return;
  }

  if (countBadge) countBadge.textContent = `${boxes.length} Boxes Found`;

  tbody.innerHTML = boxes.map(box => {
    const conf = FRUIT_CONFIG[box.fruit_type] || { color: '#BEF264', tagClass: 'tag-watermelon' };
    const pct = formatConfPct(box.confidence);

    return `
      <tr id="row-box-${box.index}" data-box-index="${box.index}">
        <td><strong style="color: ${conf.color};">#${box.index}</strong></td>
        <td>
          <span class="table-fruit-tag ${conf.tagClass}">
            <span class="fruit-dot" style="background: ${conf.color};"></span>${box.fruit_type}
          </span>
        </td>
        <td>
          <div style="display: flex; align-items: center; gap: 8px;">
            <div style="flex: 1; height: 6px; background: rgba(255,255,255,0.1); border-radius: 4px; overflow: hidden; width: 60px;">
              <div style="height: 100%; width: ${pct}%; background: ${conf.color};"></div>
            </div>
            <strong>${pct}%</strong>
          </div>
        </td>
      </tr>
    `;
  }).join('');

  // Attach hover listeners to rows
  boxes.forEach(box => {
    const row = document.getElementById(`row-box-${box.index}`);
    if (row) {
      row.addEventListener('mouseenter', () => {
        state.hoveredBoxIndex = box.index;
        renderCanvas();
        highlightTableRow(box.index);
      });
      row.addEventListener('mouseleave', () => {
        state.hoveredBoxIndex = null;
        renderCanvas();
        highlightTableRow(null);
      });
    }
  });
}

function highlightTableRow(boxIndex) {
  document.querySelectorAll('#detectionTableBody tr').forEach(r => {
    r.classList.remove('highlighted');
  });
  if (boxIndex !== null) {
    const row = document.getElementById(`row-box-${boxIndex}`);
    if (row) row.classList.add('highlighted');
  }
}

function updateUnsupportedEncounterUI(filteredCount, rawCount, result) {
  const banner = document.getElementById('unsupportedFruitBanner');
  const titleEl = document.getElementById('encounterBannerTitle');
  const descEl = document.getElementById('encounterBannerDesc');
  const actionBtn = document.getElementById('btnEncounterAction');
  const canvasOverlay = document.getElementById('canvasEncounterOverlay');
  const canvasTextEl = document.getElementById('canvasEncounterText');

  if (!result || filteredCount > 0) {
    banner?.classList.add('hidden');
    canvasOverlay?.classList.add('hidden');
    return;
  }

  let title = 'Not a Fruit or Not Supported';
  let desc = 'No supported fruit detected. This photo appears to be a non-fruit or an unsupported crop (Supported: Watermelon, Dragon Fruit, Kiwi, Orange).';
  let overlayMsg = 'Not a supported fruit or none found · Supported: Watermelon, Dragon Fruit, Kiwi, Orange';
  let actionLabel = '';
  let onAction = null;

  if (rawCount > 0) {
    const filterName = state.selectedFilter && state.selectedFilter !== 'All' ? state.selectedFilter : 'All Fruits';
    title = 'Hidden by Active Filters';
    desc = `${rawCount} supported fruit(s) were detected, but none match ${filterName} at >= ${Math.round(state.confidenceThreshold * 100)}%.`;
    overlayMsg = `${rawCount} fruit(s) hidden by ${filterName} / >= ${Math.round(state.confidenceThreshold * 100)}% filter`;
    if (state.selectedFilter && state.selectedFilter !== 'All') {
      actionLabel = 'Show All Fruits';
      onAction = () => {
        document.querySelector('.fruit-option[data-filter="All"]')?.click();
      };
    } else if (state.confidenceThreshold > 0.25) {
      actionLabel = 'Lower Threshold to 25%';
      onAction = () => {
        document.querySelector('.threshold-option[data-threshold="0.25"]')?.click();
      };
    }
  } else if (state.selectedFilter && state.selectedFilter !== 'All') {
    title = `No ${state.selectedFilter} Detected`;
    desc = `No ${state.selectedFilter} was recognized in this image. Switch back to All Fruits or try another photo.`;
    overlayMsg = `No ${state.selectedFilter} found · Switch to All Fruits or scan another photo`;
    actionLabel = 'Scan All Fruits';
    onAction = () => {
      document.querySelector('.fruit-option[data-filter="All"]')?.click();
      if (state.currentImageBlob) runDetection();
    };
  } else if (state.confidenceThreshold > 0.25) {
    actionLabel = 'Retry at 25%';
    onAction = () => {
      document.querySelector('.threshold-option[data-threshold="0.25"]')?.click();
      if (state.currentImageBlob) runDetection();
    };
  }

  if (titleEl) titleEl.textContent = title;
  if (descEl) descEl.textContent = desc;
  if (actionBtn) {
    if (actionLabel && onAction) {
      actionBtn.textContent = actionLabel;
      actionBtn.classList.remove('hidden');
      actionBtn.onclick = onAction;
    } else {
      actionBtn.classList.add('hidden');
      actionBtn.onclick = null;
    }
  }
  banner?.classList.remove('hidden');

  if (canvasTextEl) canvasTextEl.textContent = overlayMsg;
  canvasOverlay?.classList.remove('hidden');
}

function refreshFilteredDashboardView() {
  if (!state.currentResult) {
    updateUnsupportedEncounterUI(0, 0, null);
    renderCanvas();
    if (state.comparisonResults) {
      renderComparisonResults(state.comparisonResults);
    }
    return;
  }

  const allBoxes = state.currentBoxes || [];
  const filteredBoxes = allBoxes.filter(boxMatchesActiveFilters);
  const avgConf = filteredBoxes.length
    ? filteredBoxes.reduce((sum, b) => sum + Number(b.confidence || 0), 0) / filteredBoxes.length
    : 0;

  const filteredResult = {
    ...state.currentResult,
    total_count: filteredBoxes.length,
    overall_confidence: avgConf,
    bounding_boxes: filteredBoxes,
    categories: null
  };

  updateMetrics(filteredResult);
  updateFruitCounters(filteredResult);
  renderResultsTable(filteredBoxes);
  updateUnsupportedEncounterUI(filteredBoxes.length, allBoxes.length, state.currentResult);
  renderCanvas();

  if (state.comparisonResults) {
    renderComparisonResults(state.comparisonResults);
  }
}

function filterResultsTable() {
  refreshFilteredDashboardView();
}

function resetFruitCountsAndTable() {
  updateUnsupportedEncounterUI(0, 0, null);
  document.getElementById('metricTotalCount').textContent = '0';
  document.getElementById('metricAvgConf').textContent = '0.0%';
  document.getElementById('metricLatency').textContent = '-- ms';
  document.getElementById('detectedCountSummary').textContent = state.selectedModel
    ? `0 recognized (${MODEL_NAMES[state.selectedModel]})`
    : 'Select a model to recognize';

  Object.keys(FRUIT_CONFIG).forEach(fruitKey => {
    const conf = FRUIT_CONFIG[fruitKey];
    const cardEl = document.getElementById(conf.cardId);
    const countEl = document.getElementById(conf.countId);
    const statusEl = document.getElementById(conf.statusId);
    if (cardEl) cardEl.classList.remove('has-count');
    if (countEl) countEl.textContent = '0';
    if (statusEl) statusEl.textContent = '0 detected';
  });

  const tbody = document.getElementById('detectionTableBody');
  if (tbody) {
    tbody.innerHTML = `
      <tr class="empty-row">
        <td colspan="3" class="text-center text-muted">No fruits recognized yet. Upload or take a photo to begin.</td>
      </tr>
    `;
  }
  const countBadge = document.getElementById('tableCountBadge');
  if (countBadge) countBadge.textContent = '0 Boxes Found';
}

function applyDetectionResultToDashboard(result) {
  state.currentResult = result;
  state.currentBoxes = result.bounding_boxes || [];
  refreshFilteredDashboardView();
}

// -----------------------------------------------------------------------------
// Inline 3-Way Model Comparison (Dashboard)
// -----------------------------------------------------------------------------
function setupComparisonView() {
  const btnArchCompare = document.getElementById('btnArchModelComparison');
  const btnCloseInline = document.getElementById('btnCloseInlineComparison');

  const selectCompareAllMode = () => {
    hideUploadPromptModal();
    document.querySelectorAll('.arch-btn').forEach(b => b.classList.remove('active'));
    state.selectedModel = null;
    btnArchCompare?.classList.add('active');

    const summary = document.getElementById('detectedCountSummary');
    if (summary) {
      summary.textContent = state.currentImageBlob
        ? 'Compare All 3 ready — click Detect'
        : 'Compare All 3 selected';
    }
  };

  const panel = document.getElementById('inlineComparisonSection');
  btnArchCompare?.addEventListener('click', selectCompareAllMode);
  btnCloseInline?.addEventListener('click', () => {
    panel?.classList.add('hidden');
  });
  panel?.addEventListener('click', (e) => {
    if (e.target === panel) {
      panel.classList.add('hidden');
    }
  });

  const detailsPanel = document.getElementById('compDetailsPanel');
  const btnHideDetails = document.getElementById('btnHideCompDetails');

  btnHideDetails?.addEventListener('click', (e) => {
    e.stopPropagation();
    detailsPanel?.classList.add('hidden');
    document.querySelectorAll('.model-compare-card[data-compare-arch]').forEach(c => c.classList.remove('active'));
  });

  document.querySelectorAll('.model-compare-card[data-compare-arch]').forEach(card => {
    card.addEventListener('click', () => {
      const archKey = card.dataset.compareArch;
      const isAlreadyOpen = card.classList.contains('active') && detailsPanel && !detailsPanel.classList.contains('hidden');
      if (isAlreadyOpen) {
        detailsPanel.classList.add('hidden');
        card.classList.remove('active');
        return;
      }

      document.querySelectorAll('.model-compare-card[data-compare-arch]').forEach(c => {
        c.classList.toggle('active', c.dataset.compareArch === archKey);
      });
      renderComparisonModelDetails(archKey);
    });
  });
}

function renderComparisonModelDetails(archKey) {
  const detailsPanel = document.getElementById('compDetailsPanel');
  const titleEl = document.getElementById('compDetailsTitle');
  const subEl = document.getElementById('compDetailsSubtitle');
  const gridEl = document.getElementById('compDetailsFruitsGrid');
  if (!detailsPanel || !gridEl) return;

  const modelObj = state.comparisonResults?.models?.[archKey];
  if (!modelObj) {
    detailsPanel.classList.add('hidden');
    return;
  }

  const allBoxes = (modelObj.bounding_boxes || []).filter(boxMatchesActiveFilters);
  const totalCount = allBoxes.length;
  const avgConfPct = totalCount
    ? formatConfPct(allBoxes.reduce((s, b) => s + Number(b.confidence || 0), 0) / totalCount)
    : '0.0';
  const latMs = typeof modelObj.inference_time_ms === 'number'
    ? `${modelObj.inference_time_ms.toFixed(0)} ms`
    : '--';
  const runtime = modelObj.runtime || 'ONNX Runtime';

  if (titleEl) {
    titleEl.textContent = `${MODEL_NAMES[archKey] || archKey} — Full Breakdown`;
  }
  if (subEl) {
    subEl.textContent = `${runtime} · ${totalCount} ${totalCount === 1 ? 'fruit' : 'fruits'} detected · Speed ${latMs} · Avg Confidence ${avgConfPct}%`;
  }

  const fruitOrder = ['Watermelon', 'Dragon Fruit', 'Kiwi', 'Orange'];
  const grouped = {};
  fruitOrder.forEach(f => { grouped[f] = []; });
  allBoxes.forEach(b => {
    if (!grouped[b.fruit_type]) grouped[b.fruit_type] = [];
    grouped[b.fruit_type].push(Number(b.confidence || 0));
  });

  gridEl.innerHTML = Object.keys(grouped).map(fruitName => {
    const confs = grouped[fruitName];
    const count = confs.length;
    const cfg = FRUIT_CONFIG[fruitName] || { color: '#BEF264' };
    const fAvg = count ? `${formatConfPct(confs.reduce((s, v) => s + v, 0) / count)}%` : '--';
    const fBest = count ? `${formatConfPct(Math.max(...confs))}%` : '--';
    const activeStyle = count > 0 ? `border-color: ${hexToRgba(cfg.color, 0.55)};` : '';

    return `
      <div class="comp-detail-fruit-card ${count > 0 ? 'has-items' : 'empty'}" style="${activeStyle}">
        <div class="comp-detail-fruit-top">
          <span class="fruit-dot" style="background: ${cfg.color};"></span>
          <span class="comp-detail-fruit-name">${fruitName}</span>
          <span class="comp-detail-fruit-count" style="color: ${count > 0 ? cfg.color : 'var(--text-slate-500)'};">${count}</span>
        </div>
        <div class="comp-detail-fruit-meta">
          ${count > 0
            ? `<span>Avg: <strong>${fAvg}</strong></span><span>Best: <strong>${fBest}</strong></span>`
            : '<span>None detected</span>'}
        </div>
      </div>
    `;
  }).join('');

  detailsPanel.classList.remove('hidden');
  detailsPanel.scrollIntoView({ behavior: 'smooth', block: 'nearest' });
}

async function run3WayComparison() {
  if (!state.currentImageBlob) return;

  const btnArchCompare = document.getElementById('btnArchModelComparison');
  const compareText = document.getElementById('compare3BtnText');
  const runBtn = document.getElementById('btnRunInference');
  const scannerBar = document.getElementById('scannerBar');
  const summaryLabel = document.getElementById('detectedCountSummary');

  // Switch highlight cleanly from any single model to Compare All 3
  document.querySelectorAll('.arch-btn').forEach(b => b.classList.remove('active'));
  state.selectedModel = null;
  if (btnArchCompare) {
    btnArchCompare.classList.add('active');
    btnArchCompare.disabled = true;
  }
  if (compareText) compareText.textContent = 'Comparing...';
  if (runBtn) {
    runBtn.disabled = true;
    runBtn.style.opacity = '0.6';
  }
  if (scannerBar) scannerBar.classList.remove('hidden');
  if (summaryLabel) summaryLabel.textContent = 'Comparing MobileNetV3, EfficientNet-B0, and ResNet50...';

  const formData = new FormData();
  formData.append('image', state.currentImageBlob, state.currentImageBlob.name || 'image.jpg');
  formData.append('threshold', state.confidenceThreshold.toString());
  formData.append('models', 'mobilenet_v3,efficientnet_b0,resnet50');
  formData.append('speed_mode', state.speedMode || 'balanced');
  if (state.profile?.name) formData.append('farmer_name', state.profile.name);
  if (state.profile?.farm) formData.append('farm_name', state.profile.farm);
  if (state.selectedFilter && state.selectedFilter !== 'All') {
    formData.append('fruit', state.selectedFilter);
  }

  try {
    const res = await fetch(`${state.backendUrl}/api/compare`, {
      method: 'POST',
      body: formData
    });

    if (!res.ok) {
      const err = await res.json().catch(() => ({}));
      throw new Error(err.detail || `Server status ${res.status}`);
    }

    const data = await res.json();
    state.fetchedThreshold = state.confidenceThreshold;
    state.comparisonResults = data;

    const panel = document.getElementById('inlineComparisonSection');
    if (panel) {
      panel.classList.remove('hidden');
    }

    renderComparisonResults(data);
    if (state.autoSaveHistory !== false) {
      saveComparisonToHistory(data);
    }
    if (typeof window.refreshOpsRoleTab === 'function') {
      window.refreshOpsRoleTab();
    }

    // Sync main Dashboard view ONLY if user already selected a model; otherwise let user pick a card/model
    if (state.selectedModel && data.models?.[state.selectedModel]) {
      applyDetectionResultToDashboard(data.models[state.selectedModel]);
    } else if (summaryLabel) {
      summaryLabel.textContent = '3 models compared — click a model card for details';
    }

    document.getElementById('compDetailsPanel')?.classList.add('hidden');
    document.querySelectorAll('.model-compare-card[data-compare-arch]').forEach(card => {
      card.classList.toggle('active', Boolean(state.selectedModel) && card.dataset.compareArch === state.selectedModel);
    });

    if (data.summary?.is_supported_fruit === false) {
      showToast(
        data.summary.encounter_message || 'No supported fruit detected by any model — non-fruit or unsupported crop.',
        'warning'
      );
    } else {
      showToast('3-Way Group Comparison Completed!', 'success');
    }
  } catch (err) {
    console.error('Comparison error:', err);
    showToast(`Comparison failed: ${err.message}`, 'error');
  } finally {
    if (btnArchCompare) btnArchCompare.disabled = false;
    if (compareText) compareText.textContent = 'Compare All 3';
    if (scannerBar) scannerBar.classList.add('hidden');
    if (runBtn) {
      runBtn.disabled = false;
      runBtn.style.opacity = '1';
    }
  }
}

function renderComparisonPhotoCanvas(canvasId, boxes) {
  const canvas = document.getElementById(canvasId);
  if (!canvas) return;
  const ctx = canvas.getContext('2d');
  if (!ctx) return;

  const wrap = canvas.parentElement;
  const displayW = (wrap && wrap.clientWidth) || canvas.clientWidth || 340;
  const displayH = (wrap && wrap.clientHeight) || canvas.clientHeight || 198;
  const dpr = window.devicePixelRatio || 1;
  const targetW = Math.round(displayW * dpr);
  const targetH = Math.round(displayH * dpr);

  if (canvas.width !== targetW || canvas.height !== targetH) {
    canvas.width = targetW;
    canvas.height = targetH;
  }

  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  ctx.clearRect(0, 0, displayW, displayH);

  if (!state.currentImage) return;
  const img = state.currentImage;
  const scale = Math.min(displayW / img.width, displayH / img.height);
  const drawW = Math.round(img.width * scale);
  const drawH = Math.round(img.height * scale);
  const offsetX = Math.round((displayW - drawW) / 2);
  const offsetY = Math.round((displayH - drawH) / 2);

  ctx.drawImage(img, offsetX, offsetY, drawW, drawH);

  if (!boxes || !boxes.length) return;

  const placedPills = [];
  const overlapsPlaced = (px, py, pw, ph) =>
    placedPills.some(p => !(px + pw + 2 <= p.x || px >= p.x + p.w + 2 || py + ph + 2 <= p.y || py >= p.y + p.h + 2));

  boxes.forEach((box) => {
    const conf = FRUIT_CONFIG[box.fruit_type] || { color: '#BEF264' };
    const color = conf.color;
    const bx = offsetX + box.xmin * drawW;
    const by = offsetY + box.ymin * drawH;
    const bw = Math.max(4, (box.xmax - box.xmin) * drawW);
    const bh = Math.max(4, (box.ymax - box.ymin) * drawH);

    ctx.save();
    ctx.fillStyle = hexToRgba(color, 0.13);
    ctx.fillRect(bx, by, bw, bh);
    ctx.strokeStyle = color;
    ctx.lineWidth = 1.8;
    ctx.strokeRect(bx, by, bw, bh);
    ctx.restore();
  });

  ctx.save();
  ctx.font = 'bold 9.5px -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif';
  boxes.forEach((box, idx) => {
    const conf = FRUIT_CONFIG[box.fruit_type] || { color: '#BEF264' };
    const color = conf.color;
    const bx = offsetX + box.xmin * drawW;
    const by = offsetY + box.ymin * drawH;
    const bw = Math.max(4, (box.xmax - box.xmin) * drawW);
    const bh = Math.max(4, (box.ymax - box.ymin) * drawH);

    const pctTxt = `${formatConfPct(box.confidence)}%`;
    const tag = `#${box.index || idx + 1} ${box.fruit_type} ${pctTxt}`;
    const pillW = Math.min(displayW - 4, Math.round(ctx.measureText(tag).width + 10));
    const pillH = 16;

    const candidates = [
      { x: bx, y: by - pillH - 2 },
      { x: bx + 2, y: by + 2 },
      { x: bx, y: by + bh + 2 },
      { x: bx + 2, y: by + bh - pillH - 2 },
      { x: bx + bw - pillW - 2, y: by - pillH - 2 },
      { x: bx + bw - pillW - 2, y: by + 2 },
      { x: bx + 2, y: by + Math.round(bh / 2) - Math.round(pillH / 2) }
    ];

    let placed = null;
    for (const c of candidates) {
      const cx = Math.max(2, Math.min(displayW - pillW - 2, c.x));
      const cy = Math.max(2, Math.min(displayH - pillH - 2, c.y));
      if (!overlapsPlaced(cx, cy, pillW, pillH)) {
        placed = { x: cx, y: cy };
        break;
      }
    }

    // If still colliding in dense multi-fruit photos, step vertically around box until clear
    if (!placed) {
      const baseCx = Math.max(2, Math.min(displayW - pillW - 2, bx));
      for (let step = 1; step <= 8; step++) {
        for (const dir of [-1, 1]) {
          const cy = Math.max(2, Math.min(displayH - pillH - 2, by + dir * step * (pillH + 2)));
          if (!overlapsPlaced(baseCx, cy, pillW, pillH)) {
            placed = { x: baseCx, y: cy };
            break;
          }
        }
        if (placed) break;
      }
    }

    if (placed) {
      placedPills.push({ x: placed.x, y: placed.y, w: pillW, h: pillH });
      drawRoundedRect(ctx, placed.x, placed.y, pillW, pillH, 4, 'rgba(7, 14, 28, 0.92)', color, 1);
      ctx.fillStyle = '#FFFFFF';
      ctx.fillText(tag, placed.x + 5, placed.y + 11.5);
    }
  });
  ctx.restore();
}

function renderComparisonResults(data) {
  const models = data.models || {};
  const summary = data.summary || {};

  const entries = [
    {
      key: 'mobilenet_v3',
      obj: models.mobilenet_v3 || {},
      canvasEl: 'compMobCanvas',
      latEl: 'compMobLatency',
      confEl: 'compMobConf',
      cntEl: 'compMobCount',
      prevEl: 'compMobBoxesPreview',
      badgeEl: 'badgeCompMob',
      barSpeedEl: 'barMobSpeed',
      valSpeedEl: 'valMobSpeed',
      barConfEl: 'barMobConf',
      valConfEl: 'valMobConf',
      barCountEl: 'barMobCount',
      valCountEl: 'valMobCount'
    },
    {
      key: 'efficientnet_b0',
      obj: models.efficientnet_b0 || {},
      canvasEl: 'compEffCanvas',
      latEl: 'compEffLatency',
      confEl: 'compEffConf',
      cntEl: 'compEffCount',
      prevEl: 'compEffBoxesPreview',
      badgeEl: 'badgeCompEff',
      barSpeedEl: 'barEffSpeed',
      valSpeedEl: 'valEffSpeed',
      barConfEl: 'barEffConf',
      valConfEl: 'valEffConf',
      barCountEl: 'barEffCount',
      valCountEl: 'valEffCount'
    },
    {
      key: 'resnet50',
      obj: models.resnet50 || {},
      canvasEl: 'compResCanvas',
      latEl: 'compResLatency',
      confEl: 'compResConf',
      cntEl: 'compResCount',
      prevEl: 'compResBoxesPreview',
      badgeEl: 'badgeCompRes',
      barSpeedEl: 'barResSpeed',
      valSpeedEl: 'valResSpeed',
      barConfEl: 'barResConf',
      valConfEl: 'valResConf',
      barCountEl: 'barResCount',
      valCountEl: 'valResCount'
    }
  ];

  const latencies = entries
    .map(e => Number(e.obj.inference_time_ms))
    .filter(v => Number.isFinite(v) && v > 0);
  const maxLatency = latencies.length ? Math.max(...latencies) : 1;

  const filteredByKey = {};
  entries.forEach(({ key, obj }) => {
    const fBoxes = (obj.bounding_boxes || []).filter(boxMatchesActiveFilters);
    const fCount = fBoxes.length;
    const fConf = fCount ? fBoxes.reduce((s, b) => s + Number(b.confidence || 0), 0) / fCount : 0;
    filteredByKey[key] = { boxes: fBoxes, count: fCount, avgConf: fConf };
  });

  const maxCount = Math.max(1, ...entries.map(e => filteredByKey[e.key].count));
  const highestCountVal = Math.max(...entries.map(e => filteredByKey[e.key].count));
  const bestCountKeys = highestCountVal > 0
    ? entries.filter(e => filteredByKey[e.key].count === highestCountVal).map(e => e.key)
    : [];

  const activePositiveKeys = entries.filter(e => filteredByKey[e.key].count > 0).map(e => e.key);
  const dynamicBestConfKey = activePositiveKeys.length
    ? activePositiveKeys.reduce((best, k) => filteredByKey[k].avgConf > filteredByKey[best].avgConf ? k : best, activePositiveKeys[0])
    : null;

  const formatPreview = (boxes) => {
    if (!boxes.length) return '<span class="text-muted">No fruits detected</span>';
    return boxes
      .map((b, idx) => {
        const conf = FRUIT_CONFIG[b.fruit_type] || { color: '#BEF264' };
        const pct = formatConfPct(b.confidence);
        return `
          <div class="comp-det-card" style="border-color: ${hexToRgba(conf.color, 0.45)};">
            <span class="comp-det-head">
              <span class="fruit-dot" style="background: ${conf.color};"></span>
              <span class="comp-det-name">#${b.index || idx + 1} ${b.fruit_type}</span>
            </span>
            <span class="comp-det-conf" style="color: ${conf.color};">${pct}%</span>
          </div>
        `;
      })
      .join('');
  };

  entries.forEach(({ key, obj, canvasEl, latEl, confEl, cntEl, prevEl, badgeEl, barSpeedEl, valSpeedEl, barConfEl, valConfEl, barCountEl, valCountEl }) => {
    const fStats = filteredByKey[key];
    const hasLat = typeof obj.inference_time_ms === 'number' && Number.isFinite(obj.inference_time_ms);
    const latMs = hasLat ? obj.inference_time_ms : null;
    const count = fStats.count;
    const hasConf = count > 0;
    const confPct = hasConf ? Number(formatConfPct(fStats.avgConf)) : 0;

    const latText = latMs !== null ? `${latMs.toFixed(0)} ms` : '--';
    const confText = hasConf ? `${formatConfPct(fStats.avgConf)}%` : '--';
    const cntText = `${count} ${count === 1 ? 'fruit' : 'fruits'}`;

    const elLat = document.getElementById(latEl);
    const elConf = document.getElementById(confEl);
    const elCnt = document.getElementById(cntEl);
    const elPrev = document.getElementById(prevEl);
    const elBadge = document.getElementById(badgeEl);

    if (elLat) elLat.textContent = latText;
    if (elConf) elConf.textContent = confText;
    if (elCnt) elCnt.textContent = cntText;
    if (elPrev) elPrev.innerHTML = formatPreview(fStats.boxes);
    renderComparisonPhotoCanvas(canvasEl, fStats.boxes);
    requestAnimationFrame(() => renderComparisonPhotoCanvas(canvasEl, fStats.boxes));

    // Chart 1: Real-time Speed Bar
    const speedBar = document.getElementById(barSpeedEl);
    const speedVal = document.getElementById(valSpeedEl);
    if (speedBar) {
      const pct = latMs !== null ? Math.max(6, Math.min(100, (latMs / maxLatency) * 100)) : 0;
      speedBar.style.width = `${pct.toFixed(1)}%`;
      speedBar.classList.toggle('winner', summary.fastest_model === key);
    }
    if (speedVal) speedVal.textContent = latText;

    // Chart 2: Real-time Confidence Bar
    const confBar = document.getElementById(barConfEl);
    const confVal = document.getElementById(valConfEl);
    if (confBar) {
      const pct = hasConf ? Math.max(4, Math.min(100, confPct)) : 0;
      confBar.style.width = `${pct.toFixed(1)}%`;
      confBar.classList.toggle('winner', dynamicBestConfKey === key);
    }
    if (confVal) confVal.textContent = confText;

    // Chart 3: Real-time Fruits Found Bar
    const countBar = document.getElementById(barCountEl);
    const countVal = document.getElementById(valCountEl);
    if (countBar) {
      const pct = count > 0 ? Math.max(8, Math.min(100, (count / maxCount) * 100)) : 0;
      countBar.style.width = `${pct.toFixed(1)}%`;
      countBar.classList.toggle('winner', bestCountKeys.includes(key));
    }
    if (countVal) countVal.textContent = `${count}`;

    // Winner badge on card
    if (elBadge) {
      const isFast = summary.fastest_model === key;
      const isBestConf = dynamicBestConfKey === key;
      if (isFast && isBestConf) {
        elBadge.textContent = 'Fastest & Top Conf';
        elBadge.className = 'comp-badge speed';
      } else if (isFast) {
        elBadge.textContent = 'Fastest';
        elBadge.className = 'comp-badge speed';
      } else if (isBestConf) {
        elBadge.textContent = 'Top Confidence';
        elBadge.className = 'comp-badge balanced';
      } else {
        elBadge.className = 'comp-badge hidden';
      }
    }
  });

  // Update Chart Winner Pills & Beginner Takeaway
  const speedBadge = document.getElementById('winnerSpeedBadge');
  if (speedBadge && summary.fastest_model) {
    speedBadge.textContent = `Fastest: ${MODEL_NAMES[summary.fastest_model] || summary.fastest_model}`;
    speedBadge.classList.remove('hidden');
  } else if (speedBadge) {
    speedBadge.classList.add('hidden');
  }

  const confBadge = document.getElementById('winnerConfBadge');
  if (confBadge && dynamicBestConfKey) {
    confBadge.textContent = `Highest: ${MODEL_NAMES[dynamicBestConfKey] || dynamicBestConfKey}`;
    confBadge.classList.remove('hidden');
  } else if (confBadge) {
    confBadge.classList.add('hidden');
  }

  const countBadge = document.getElementById('winnerCountBadge');
  if (countBadge && bestCountKeys.length) {
    countBadge.textContent = bestCountKeys.length === 3
      ? `All Tied (${highestCountVal})`
      : `Most: ${bestCountKeys.map(k => MODEL_NAMES[k] || k).join(', ')}`;
    countBadge.classList.remove('hidden');
  } else if (countBadge) {
    countBadge.classList.add('hidden');
  }

  const takeawayEl = document.getElementById('compTakeawayBadge');
  if (takeawayEl) {
    const parts = [];
    if (summary.fastest_model) parts.push(`Fastest: ${MODEL_NAMES[summary.fastest_model]}`);
    if (dynamicBestConfKey) parts.push(`Most Sure: ${MODEL_NAMES[dynamicBestConfKey]}`);
    if (parts.length) {
      takeawayEl.textContent = parts.join('  ·  ');
      takeawayEl.classList.remove('hidden');
    } else {
      takeawayEl.classList.add('hidden');
    }
  }

  const compBanner = document.getElementById('unsupportedComparisonBanner');
  const compTitle = document.getElementById('compEncounterTitle');
  const compDesc = document.getElementById('compEncounterDesc');
  if (compBanner) {
    if (highestCountVal === 0) {
      const f = state.selectedFilter && state.selectedFilter !== 'All' ? state.selectedFilter : null;
      if (compTitle) compTitle.textContent = f ? `No ${f} Detected Across All 3 Models` : 'Not a Fruit or Not Supported';
      if (compDesc) {
        compDesc.textContent = f
          ? `None of the 3 models detected ${f} at >= ${Math.round(state.confidenceThreshold * 100)}%. Switch to All Fruits or adjust threshold.`
          : 'None of the 3 models recognized Watermelon, Dragon Fruit, Kiwi, or Orange. This photo appears to show a non-fruit or unsupported fruit.';
      }
      compBanner.classList.remove('hidden');
    } else {
      compBanner.classList.add('hidden');
    }
  }
}

// -----------------------------------------------------------------------------
// History Management
// -----------------------------------------------------------------------------
function loadHistoryFromStorage() {
  try {
    const raw = localStorage.getItem('fruitscan_history');
    if (raw) {
      state.history = JSON.parse(raw);
    }
  } catch (_) {
    state.history = [];
  }
  updateHistoryCounter();
}

const HISTORY_IMG_DB_NAME = 'FruitScanOriginalDB';
const HISTORY_IMG_STORE = 'scanImages';
const historyOriginalUrlCache = new Map();
let historyImgDbPromise = null;

function openHistoryImageDb() {
  if (typeof indexedDB === 'undefined') return Promise.resolve(null);
  if (historyImgDbPromise) return historyImgDbPromise;
  historyImgDbPromise = new Promise((resolve) => {
    try {
      const req = indexedDB.open(HISTORY_IMG_DB_NAME, 1);
      req.onupgradeneeded = () => {
        const db = req.result;
        if (!db.objectStoreNames.contains(HISTORY_IMG_STORE)) {
          db.createObjectStore(HISTORY_IMG_STORE);
        }
      };
      req.onsuccess = () => resolve(req.result);
      req.onerror = () => resolve(null);
    } catch (_) {
      resolve(null);
    }
  });
  return historyImgDbPromise;
}

async function saveOriginalScanImage(id, imageData) {
  if (!id || !imageData) return;
  try {
    if (imageData instanceof Blob) {
      if (historyOriginalUrlCache.has(id)) {
        URL.revokeObjectURL(historyOriginalUrlCache.get(id));
      }
      historyOriginalUrlCache.set(id, URL.createObjectURL(imageData));
    } else if (typeof imageData === 'string') {
      historyOriginalUrlCache.set(id, imageData);
    }
    const db = await openHistoryImageDb();
    if (!db) return;
    await new Promise((resolve) => {
      try {
        const tx = db.transaction(HISTORY_IMG_STORE, 'readwrite');
        tx.objectStore(HISTORY_IMG_STORE).put(imageData, id);
        tx.oncomplete = () => resolve();
        tx.onerror = () => resolve();
      } catch (_) {
        resolve();
      }
    });
  } catch (_) {}
}

async function loadOriginalScanImage(id) {
  if (!id) return null;
  if (historyOriginalUrlCache.has(id)) {
    return historyOriginalUrlCache.get(id);
  }
  try {
    const db = await openHistoryImageDb();
    if (!db) return null;
    const record = await new Promise((resolve) => {
      try {
        const tx = db.transaction(HISTORY_IMG_STORE, 'readonly');
        const req = tx.objectStore(HISTORY_IMG_STORE).get(id);
        req.onsuccess = () => resolve(req.result || null);
        req.onerror = () => resolve(null);
      } catch (_) {
        resolve(null);
      }
    });
    if (!record) return null;
    const url = record instanceof Blob ? URL.createObjectURL(record) : String(record);
    historyOriginalUrlCache.set(id, url);
    return url;
  } catch (_) {
    return null;
  }
}

async function clearOriginalScanImages() {
  historyOriginalUrlCache.forEach((url) => {
    if (typeof url === 'string' && url.startsWith('blob:')) {
      URL.revokeObjectURL(url);
    }
  });
  historyOriginalUrlCache.clear();
  try {
    const db = await openHistoryImageDb();
    if (!db) return;
    await new Promise((resolve) => {
      try {
        const tx = db.transaction(HISTORY_IMG_STORE, 'readwrite');
        tx.objectStore(HISTORY_IMG_STORE).clear();
        tx.oncomplete = () => resolve();
        tx.onerror = () => resolve();
      } catch (_) {
        resolve();
      }
    });
  } catch (_) {}
}

function createHistoryPreviewDataUrl() {
  if (!state.currentImage) return '';
  const maxSide = 480;
  const srcW = state.currentImage.naturalWidth || state.currentImage.width || 480;
  const srcH = state.currentImage.naturalHeight || state.currentImage.height || 360;
  const scale = Math.min(1, maxSide / Math.max(srcW, srcH));
  const targetW = Math.max(1, Math.round(srcW * scale));
  const targetH = Math.max(1, Math.round(srcH * scale));

  const thumbCanvas = document.createElement('canvas');
  thumbCanvas.width = targetW;
  thumbCanvas.height = targetH;
  const tctx = thumbCanvas.getContext('2d');
  tctx.drawImage(state.currentImage, 0, 0, targetW, targetH);
  return thumbCanvas.toDataURL('image/jpeg', 0.85);
}

function persistOriginalImageKey(storageKey) {
  if (!state.currentImage || !storageKey) return;
  if (state.currentImageBlob instanceof Blob) {
    saveOriginalScanImage(storageKey, state.currentImageBlob);
  } else {
    const srcW = state.currentImage.naturalWidth || state.currentImage.width || 480;
    const srcH = state.currentImage.naturalHeight || state.currentImage.height || 360;
    const origCanvas = document.createElement('canvas');
    origCanvas.width = srcW;
    origCanvas.height = srcH;
    origCanvas.getContext('2d').drawImage(state.currentImage, 0, 0, srcW, srcH);
    saveOriginalScanImage(storageKey, origCanvas.toDataURL('image/png'));
  }
}

function buildCategoriesFromResult(result) {
  if (Array.isArray(result?.categories) && result.categories.length) {
    return result.categories;
  }
  const counts = {};
  (result?.bounding_boxes || []).forEach(b => {
    const fn = b.fruit_type || b.label || 'Fruit';
    counts[fn] = (counts[fn] || 0) + 1;
  });
  return Object.entries(counts).map(([fruit_type, count]) => ({ fruit_type, count }));
}

function commitHistoryEntries(newEntries) {
  if (!newEntries || !newEntries.length) return;
  state.history.unshift(...newEntries);
  while (state.history.length > 45) state.history.pop();

  while (state.history.length > 0) {
    try {
      localStorage.setItem('fruitscan_history', JSON.stringify(state.history));
      break;
    } catch (_) {
      state.history.pop();
    }
  }
  updateHistoryCounter();
}

function saveScanToHistory(result) {
  if (!state.currentImage || !result) return;

  const previewDataUrl = createHistoryPreviewDataUrl();
  const id = result.ops_scan_id || ('scan_' + Date.now());
  const entry = {
    id,
    ops_scan_id: result.ops_scan_id || '',
    originalImageKey: id,
    source: 'detect',
    timestamp: new Date().toISOString(),
    thumbnail: previewDataUrl,
    imageDataUrl: previewDataUrl,
    hasOriginalImage: true,
    model: state.selectedModel,
    speed_mode: state.speedMode || 'balanced',
    threshold: state.confidenceThreshold,
    farmer_name: (state.profile?.name || '').trim() || 'Farmer',
    farm_name: (state.profile?.farm || '').trim(),
    totalCount: result.total_count ?? (result.bounding_boxes || []).length,
    confidence: result.overall_confidence ?? 0,
    latencyMs: result.inference_time_ms ?? 0,
    categories: buildCategoriesFromResult(result),
    boxes: result.bounding_boxes || []
  };

  persistOriginalImageKey(entry.originalImageKey);
  commitHistoryEntries([entry]);
}

function saveComparisonToHistory(comparisonData) {
  if (!state.currentImage || !comparisonData?.models) return;

  const previewDataUrl = createHistoryPreviewDataUrl();
  const ts = Date.now();
  const origKey = `cmp_${ts}`;
  const isoNow = new Date().toISOString();
  const archOrder = ['mobilenet_v3', 'efficientnet_b0', 'resnet50'];
  const entries = [];

  archOrder.forEach((archKey, idx) => {
    const mRes = comparisonData.models[archKey];
    if (!mRes || mRes.error) return;
    const boxes = mRes.bounding_boxes || [];
    entries.push({
      id: mRes.ops_scan_id || `scan_${ts}_${idx}`,
      ops_scan_id: mRes.ops_scan_id || '',
      originalImageKey: origKey,
      source: 'compare',
      timestamp: isoNow,
      thumbnail: previewDataUrl,
      imageDataUrl: previewDataUrl,
      hasOriginalImage: true,
      model: archKey,
      speed_mode: state.speedMode || 'balanced',
      threshold: state.confidenceThreshold,
      farmer_name: (state.profile?.name || '').trim() || 'Farmer',
      farm_name: (state.profile?.farm || '').trim(),
      totalCount: mRes.total_count ?? boxes.length,
      confidence: mRes.overall_confidence ?? 0,
      latencyMs: mRes.inference_time_ms ?? 0,
      categories: buildCategoriesFromResult(mRes),
      boxes
    });
  });

  if (!entries.length) return;
  state.latestCompareHistoryItems = entries;
  persistOriginalImageKey(origKey);
  commitHistoryEntries(entries);
}

function updateHistoryCounter() {
  const count = (state.history || []).length;
  const counter = document.getElementById('historyNavCounter');
  if (counter) counter.textContent = count.toString();

  const todayEl = document.getElementById('headerTodayScansCount');
  if (todayEl) {
    const todayCount = (state.history || []).filter(item => historyItemMatchesDateFilter(item, 'today')).length;
    todayEl.textContent = `Today: ${todayCount} ${todayCount === 1 ? 'scan' : 'scans'}`;
  }

  const storageEl = document.getElementById('settingsStorageSummary');
  if (storageEl) {
    storageEl.textContent = `${count} recorded ${count === 1 ? 'scan' : 'scans'} stored locally`;
  }
}

function historyItemMatchesDateFilter(item, dateFilter) {
  if (!dateFilter || dateFilter === 'all') return true;
  const d = new Date(item.timestamp);
  if (Number.isNaN(d.getTime())) return false;

  const now = new Date();
  const startToday = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  if (dateFilter === 'today') {
    return d >= startToday;
  }
  if (dateFilter === 'yesterday') {
    const startYesterday = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1);
    return d >= startYesterday && d < startToday;
  }
  if (dateFilter === 'last7') {
    const startLast7 = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 6);
    return d >= startLast7;
  }
  if (dateFilter === 'month') {
    return d.getFullYear() === now.getFullYear() && d.getMonth() === now.getMonth();
  }
  return true;
}

function getFilteredHistoryItems() {
  let items = state.history || [];
  if (state.selectedHistoryFilter && state.selectedHistoryFilter !== 'All') {
    const target = state.selectedHistoryFilter.toLowerCase();
    items = items.filter(item => {
      const inCat = (item.categories || []).some(c => (c.fruit_type || '').toLowerCase().includes(target) && (c.count || 0) > 0);
      const inBoxes = (item.boxes || []).some(b => ((b.fruit_type || b.label || '')).toLowerCase().includes(target));
      return inCat || inBoxes;
    });
  }
  if (state.selectedHistoryDateFilter && state.selectedHistoryDateFilter !== 'all') {
    items = items.filter(item => historyItemMatchesDateFilter(item, state.selectedHistoryDateFilter));
  }
  return items;
}

function showHistoryListView() {
  state.inspectedHistoryId = null;
  document.getElementById('historyDetailView')?.classList.add('hidden');
  document.getElementById('historyCardToolbar')?.classList.remove('hidden');
  document.getElementById('historyActionsBar')?.classList.remove('hidden');
  document.getElementById('historyFiltersRow')?.classList.remove('hidden');
  document.getElementById('historyList')?.classList.remove('hidden');
}

function renderHistoryList() {
  showHistoryListView();
  const listEl = document.getElementById('historyList');
  if (!listEl) return;

  if (!state.history || state.history.length === 0) {
    listEl.innerHTML = `
      <div class="empty-history-box" id="emptyHistoryBox">
        <div class="upload-icon-circle">
          <svg width="28" height="28" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
            <circle cx="12" cy="12" r="10"></circle>
            <polyline points="12 6 12 12 16 14"></polyline>
          </svg>
        </div>
        <h3>No Scan History Yet</h3>
        <p>Scan a fruit photo on the Dashboard to see recorded detections here.</p>
      </div>
    `;
    return;
  }

  const items = getFilteredHistoryItems();

  if (items.length === 0) {
    const fruitLabel = state.selectedHistoryFilter === 'All' ? '' : `${state.selectedHistoryFilter} `;
    const dateLabels = {
      all: '',
      today: 'from Today',
      yesterday: 'from Yesterday',
      last7: 'from the Last 7 Days',
      month: 'from This Month'
    };
    const dateLabel = dateLabels[state.selectedHistoryDateFilter] || '';
    listEl.innerHTML = `
      <div class="empty-history-box">
        <div class="upload-icon-circle">
          <svg width="26" height="26" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
            <circle cx="11" cy="11" r="8"></circle>
            <line x1="21" y1="21" x2="16.65" y2="16.65"></line>
          </svg>
        </div>
        <h3>No Matching Scans Found</h3>
        <p>No recorded ${fruitLabel}scans ${dateLabel}. Adjust the Fruit or Date filter above to view all history.</p>
      </div>
    `;
    return;
  }

  listEl.innerHTML = items.map(item => {
    const dateStr = new Date(item.timestamp).toLocaleString();
    const tagsHtml = (item.categories || []).map(cat => {
      const conf = FRUIT_CONFIG[cat.fruit_type] || { color: '#BEF264' };
      return `<span class="history-tag" style="background: ${hexToRgba(conf.color, 0.15)}; color: ${conf.color}; border: 1px solid ${hexToRgba(conf.color, 0.3)};">${cat.count} ${cat.fruit_type}</span>`;
    }).join(' ');
    const imgSrc = item.imageDataUrl || item.thumbnail || '';

    const modelLabel = MODEL_NAMES[item.model] || item.model;
    const sourceSuffix = item.source === 'compare' ? ' (Compare)' : '';

    return `
      <div class="history-item-card" data-history-id="${item.id}" onclick="inspectHistoryScan('${item.id}')">
        <img src="${imgSrc}" alt="Scan Thumbnail" class="history-thumb">
        <div class="history-details">
          <div class="history-time">${dateStr} &bull; ${modelLabel}${sourceSuffix} &bull; ${item.latencyMs} ms</div>
          <div class="history-title-row">${item.totalCount} ${item.totalCount === 1 ? 'Fruit' : 'Fruits'} Detected (${formatConfPct(item.confidence)}% avg)</div>
          <div class="history-tags">${tagsHtml || '<span class="text-muted">No fruits detected</span>'}</div>
        </div>
        <button type="button" class="btn btn-secondary btn-sm" onclick="event.stopPropagation(); inspectHistoryScan('${item.id}')">Details</button>
      </div>
    `;
  }).join('');
}

function drawBoxesOnImageCanvas(ctx, img, boxes, canvasW, canvasH, fontPx = 11, options = {}) {
  ctx.clearRect(0, 0, canvasW, canvasH);
  ctx.imageSmoothingEnabled = true;
  ctx.imageSmoothingQuality = 'high';

  const imgW = img.naturalWidth || img.width || 1;
  const imgH = img.naturalHeight || img.height || 1;
  let scale = Math.min(canvasW / imgW, canvasH / imgH);
  if (options.maxUpscale && scale > options.maxUpscale) {
    scale = options.maxUpscale;
  }
  const drawW = Math.round(imgW * scale);
  const drawH = Math.round(imgH * scale);
  const offsetX = Math.round((canvasW - drawW) / 2);
  const offsetY = Math.round((canvasH - drawH) / 2);

  ctx.drawImage(img, offsetX, offsetY, drawW, drawH);
  if (!boxes || !boxes.length) return;

  const placedPills = [];
  const overlapsPlaced = (px, py, pw, ph) =>
    placedPills.some(p => !(px + pw + 2 <= p.x || px >= p.x + p.w + 2 || py + ph + 2 <= p.y || py >= p.y + p.h + 2));

  boxes.forEach((box) => {
    const fName = box.fruit_type || box.label || 'Fruit';
    const conf = FRUIT_CONFIG[fName] || { color: '#BEF264' };
    const color = conf.color;
    const bx = offsetX + box.xmin * drawW;
    const by = offsetY + box.ymin * drawH;
    const bw = Math.max(4, (box.xmax - box.xmin) * drawW);
    const bh = Math.max(4, (box.ymax - box.ymin) * drawH);

    ctx.save();
    ctx.fillStyle = hexToRgba(color, 0.14);
    ctx.fillRect(bx, by, bw, bh);
    ctx.strokeStyle = color;
    ctx.lineWidth = Math.max(1.8, fontPx * 0.2);
    ctx.strokeRect(bx, by, bw, bh);
    ctx.restore();
  });

  ctx.save();
  ctx.font = `bold ${fontPx}px -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif`;
  const pillH = Math.round(fontPx + 7);
  boxes.forEach((box, idx) => {
    const fName = box.fruit_type || box.label || 'Fruit';
    const conf = FRUIT_CONFIG[fName] || { color: '#BEF264' };
    const color = conf.color;
    const bx = offsetX + box.xmin * drawW;
    const by = offsetY + box.ymin * drawH;
    const bw = Math.max(4, (box.xmax - box.xmin) * drawW);
    const bh = Math.max(4, (box.ymax - box.ymin) * drawH);

    const pctTxt = `${formatConfPct(box.confidence)}%`;
    const tag = `#${box.index || idx + 1} ${fName} ${pctTxt}`;
    const pillW = Math.min(canvasW - 4, Math.round(ctx.measureText(tag).width + 12));

    const candidates = [
      { x: bx, y: by - pillH - 2 },
      { x: bx + 2, y: by + 2 },
      { x: bx, y: by + bh + 2 },
      { x: bx + 2, y: by + bh - pillH - 2 },
      { x: bx + bw - pillW - 2, y: by + 2 }
    ];

    let placed = null;
    for (const c of candidates) {
      const cx = Math.max(2, Math.min(canvasW - pillW - 2, c.x));
      const cy = Math.max(2, Math.min(canvasH - pillH - 2, c.y));
      if (!overlapsPlaced(cx, cy, pillW, pillH)) {
        placed = { x: cx, y: cy };
        break;
      }
    }
    if (!placed) {
      const baseCx = Math.max(2, Math.min(canvasW - pillW - 2, bx));
      for (let step = 1; step <= 8; step++) {
        for (const dir of [-1, 1]) {
          const cy = Math.max(2, Math.min(canvasH - pillH - 2, by + dir * step * (pillH + 2)));
          if (!overlapsPlaced(baseCx, cy, pillW, pillH)) {
            placed = { x: baseCx, y: cy };
            break;
          }
        }
        if (placed) break;
      }
    }

    if (placed) {
      placedPills.push({ x: placed.x, y: placed.y, w: pillW, h: pillH });
      drawRoundedRect(ctx, placed.x, placed.y, pillW, pillH, 4, 'rgba(7, 14, 28, 0.92)', color, 1);
      ctx.fillStyle = '#FFFFFF';
      ctx.fillText(tag, placed.x + 6, placed.y + pillH - 5);
    }
  });
  ctx.restore();
}

function renderHistoryDetailCanvas(item, img, hasOriginal = false) {
  const canvas = document.getElementById('historyDetailCanvas');
  if (!canvas || !img) return;
  const ctx = canvas.getContext('2d');
  if (!ctx) return;

  const wrap = canvas.parentElement;
  const displayW = (wrap && wrap.clientWidth) || canvas.clientWidth || 520;
  const displayH = (wrap && wrap.clientHeight) || canvas.clientHeight || 340;
  const dpr = window.devicePixelRatio || 1;
  const targetW = Math.round(displayW * dpr);
  const targetH = Math.round(displayH * dpr);

  if (canvas.width !== targetW || canvas.height !== targetH) {
    canvas.width = targetW;
    canvas.height = targetH;
  }

  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  const imgW = img.naturalWidth || img.width || 0;
  const imgH = img.naturalHeight || img.height || 0;
  const maxUpscale = !hasOriginal && Math.max(imgW, imgH) <= 180 ? 2.0 : null;
  drawBoxesOnImageCanvas(ctx, img, item.boxes || [], displayW, displayH, 10.5, { maxUpscale });
}

window.inspectHistoryScan = async function(id) {
  const item = state.history.find(h => h.id === id);
  if (!item) return;

  state.inspectedHistoryId = id;
  document.getElementById('historyCardToolbar')?.classList.add('hidden');
  document.getElementById('historyActionsBar')?.classList.add('hidden');
  document.getElementById('historyFiltersRow')?.classList.add('hidden');
  document.getElementById('historyList')?.classList.add('hidden');
  document.getElementById('historyDetailView')?.classList.remove('hidden');

  const dateStr = new Date(item.timestamp).toLocaleString();
  const modelName = MODEL_NAMES[item.model] || item.model || 'Unknown Model';
  const metaEl = document.getElementById('historyDetailMeta');
  if (metaEl) metaEl.textContent = `${dateStr} · ${modelName}`;

  const totalEl = document.getElementById('histDetTotal');
  const confEl = document.getElementById('histDetConf');
  const latEl = document.getElementById('histDetLatency');
  if (totalEl) totalEl.textContent = `${item.totalCount ?? 0}`;
  if (confEl) confEl.textContent = `${formatConfPct(item.confidence)}%`;
  if (latEl) latEl.textContent = `${item.latencyMs ?? 0} ms`;

  const fruitGridEl = document.getElementById('historyDetailFruitsGrid');
  if (fruitGridEl) {
    const fruitOrder = ['Watermelon', 'Dragon Fruit', 'Kiwi', 'Orange'];
    const counts = {};
    fruitOrder.forEach(f => { counts[f] = []; });
    (item.boxes || []).forEach(b => {
      const fn = b.fruit_type || b.label || 'Fruit';
      if (!counts[fn]) counts[fn] = [];
      counts[fn].push(Number(b.confidence || 0));
    });
    fruitGridEl.innerHTML = Object.keys(counts).map(fn => {
      const list = counts[fn];
      const cnt = list.length || ((item.categories || []).find(c => c.fruit_type === fn)?.count || 0);
      const cfg = FRUIT_CONFIG[fn] || { color: '#BEF264' };
      const avgTxt = list.length ? `${formatConfPct(list.reduce((a, b) => a + b, 0) / list.length)}%` : '--';
      return `
        <div class="comp-detail-fruit-card ${cnt > 0 ? '' : 'empty'}" style="${cnt > 0 ? `border-color: ${hexToRgba(cfg.color, 0.5)};` : ''}">
          <div class="comp-detail-fruit-top">
            <span class="fruit-dot" style="background: ${cfg.color};"></span>
            <span class="comp-detail-fruit-name">${fn}</span>
            <span class="comp-detail-fruit-count" style="color: ${cnt > 0 ? cfg.color : 'var(--text-slate-500)'};">${cnt}</span>
          </div>
          <div class="comp-detail-fruit-meta">
            <span>${cnt > 0 ? `Avg: <strong>${avgTxt}</strong>` : 'None detected'}</span>
          </div>
        </div>
      `;
    }).join('');
  }

  const allListEl = document.getElementById('historyDetailAllList');
  if (allListEl) {
    const boxes = (item.boxes || []).slice().sort((a, b) => (a.index || 0) - (b.index || 0));
    allListEl.innerHTML = boxes.length
      ? boxes.map((b, idx) => {
          const fn = b.fruit_type || b.label || 'Fruit';
          const cfg = FRUIT_CONFIG[fn] || { color: '#BEF264' };
          const pct = formatConfPct(b.confidence);
          return `
            <div class="comp-det-card" style="border-color: ${hexToRgba(cfg.color, 0.45)};">
              <span class="comp-det-head">
                <span class="fruit-dot" style="background: ${cfg.color};"></span>
                <span class="comp-det-name">#${b.index || idx + 1} ${fn}</span>
              </span>
              <span class="comp-det-conf" style="color: ${cfg.color};">${pct}%</span>
            </div>
          `;
        }).join('')
      : '<span class="text-muted">No individual detections recorded.</span>';
  }

  const originalSrc = await loadOriginalScanImage(item.originalImageKey || item.id);
  if (state.inspectedHistoryId !== id) return;

  const fallbackSrc = item.imageDataUrl || item.thumbnail || '';
  const chosenSrc = originalSrc || fallbackSrc;
  const hasOriginal = Boolean(originalSrc);

  const img = new Image();
  img.onload = () => {
    if (state.inspectedHistoryId !== id) return;
    renderHistoryDetailCanvas(item, img, hasOriginal);
    requestAnimationFrame(() => {
      if (state.inspectedHistoryId === id) {
        renderHistoryDetailCanvas(item, img, hasOriginal);
      }
    });
  };
  img.src = chosenSrc;
};

window.loadHistoryScan = window.inspectHistoryScan;

document.getElementById('btnHistoryDetailBack')?.addEventListener('click', () => {
  showHistoryListView();
});

document.getElementById('btnClearHistory')?.addEventListener('click', async () => {
  const ok = await showConfirmModal({
    title: 'Clear Scan History',
    message: 'Are you sure you want to clear all saved scan history from this browser?',
    confirmText: 'Clear History',
    confirmTone: 'danger'
  });
  if (ok) {
    state.history = [];
    localStorage.removeItem('fruitscan_history');
    clearOriginalScanImages();
    updateHistoryCounter();
    renderHistoryList();
    showToast('Scan history cleared', 'success');
  }
});

function csvEscape(val) {
  const s = String(val ?? '').replace(/\r?\n/g, ' ');
  return /[",]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
}

function triggerFileDownload(blob, filename) {
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url;
  a.download = filename;
  document.body.appendChild(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}

function exportHistoryAsCsv(customItems = null) {
  const items = Array.isArray(customItems) && customItems.length ? customItems : getFilteredHistoryItems();
  if (!items.length) {
    showToast('No history available to export', 'error');
    return;
  }

  const headers = [
    'Scan ID',
    'Timestamp',
    'Architecture',
    'Total Fruits',
    'Avg Confidence (%)',
    'Inference Time (ms)',
    'Watermelon',
    'Dragon Fruit',
    'Kiwi',
    'Orange',
    'Fruit Breakdown'
  ];

  const rows = items.map(item => {
    const counts = { Watermelon: 0, 'Dragon Fruit': 0, Kiwi: 0, Orange: 0 };
    (item.categories || []).forEach(c => {
      if (counts.hasOwnProperty(c.fruit_type)) counts[c.fruit_type] = c.count || 0;
    });
    const breakdown = (item.categories || [])
      .filter(c => (c.count || 0) > 0)
      .map(c => `${c.count} ${c.fruit_type}`)
      .join('; ') || 'None';

    return [
      item.id,
      new Date(item.timestamp).toLocaleString(),
      MODEL_NAMES[item.model] || item.model || 'Unknown',
      item.totalCount ?? 0,
      formatConfPct(item.confidence),
      item.latencyMs ?? 0,
      counts.Watermelon,
      counts['Dragon Fruit'],
      counts.Kiwi,
      counts.Orange,
      breakdown
    ].map(csvEscape).join(',');
  });

  const csvContent = '\uFEFF' + [headers.join(','), ...rows].join('\r\n');
  const blob = new Blob([csvContent], { type: 'text/csv;charset=utf-8;' });
  triggerFileDownload(blob, `fruitscan_history_${Date.now()}.csv`);
  showToast(`Exported ${items.length} scan(s) as CSV`, 'success');
}

function pdfAscii(text) {
  return String(text ?? '')
    .replace(/[^\x20-\x7E]/g, '-')
    .replace(/\\/g, '\\\\')
    .replace(/\(/g, '\\(')
    .replace(/\)/g, '\\)');
}

async function renderAnnotatedHistoryJpeg(item, maxSide = 840) {
  const originalSrc = await loadOriginalScanImage(item.originalImageKey || item.id);
  const src = originalSrc || item.imageDataUrl || item.thumbnail;
  if (!src) return null;

  return new Promise((resolve) => {
    const img = new Image();
    img.onload = () => {
      try {
        const imgW = img.naturalWidth || img.width || 480;
        const imgH = img.naturalHeight || img.height || 360;
        const sc = Math.min(1.5, maxSide / Math.max(imgW, imgH));
        const cw = Math.max(160, Math.round(imgW * sc));
        const ch = Math.max(120, Math.round(imgH * sc));
        const off = document.createElement('canvas');
        off.width = cw;
        off.height = ch;
        const octx = off.getContext('2d');
        octx.fillStyle = '#F8FAFC';
        octx.fillRect(0, 0, cw, ch);
        const labelPx = Math.min(18, Math.max(11, Math.round(Math.max(cw, ch) * 0.022)));
        drawBoxesOnImageCanvas(octx, img, item.boxes || [], cw, ch, labelPx);

        const dataUrl = off.toDataURL('image/jpeg', 0.92);
        const base64 = dataUrl.split(',')[1];
        const binStr = atob(base64);
        const bytes = new Uint8Array(binStr.length);
        for (let i = 0; i < binStr.length; i++) {
          bytes[i] = binStr.charCodeAt(i);
        }
        resolve({ bytes, width: cw, height: ch });
      } catch (_) {
        resolve(null);
      }
    };
    img.onerror = () => resolve(null);
    img.src = src;
  });
}

function getFruitBreakdownForReport(item) {
  const specs = [
    { name: 'Watermelon', rgb: '0.13 0.77 0.37' },
    { name: 'Dragon Fruit', rgb: '0.93 0.28 0.60' },
    { name: 'Kiwi', rgb: '0.85 0.62 0.03' },
    { name: 'Orange', rgb: '0.98 0.45 0.09' }
  ];
  const confsByFruit = {};
  specs.forEach(s => { confsByFruit[s.name] = []; });
  (item.boxes || []).forEach(b => {
    const fn = b.fruit_type || b.label || 'Fruit';
    if (!confsByFruit[fn]) confsByFruit[fn] = [];
    confsByFruit[fn].push(Number(b.confidence || 0));
  });
  return specs.map(s => {
    const list = confsByFruit[s.name] || [];
    const catCount = (item.categories || []).find(c => c.fruit_type === s.name)?.count || 0;
    const count = list.length || catCount;
    const avgPct = list.length
      ? `${formatConfPct(list.reduce((a, b) => a + b, 0) / list.length)}%`
      : '--';
    return { name: s.name, rgb: s.rgb, count, avgPct };
  });
}

async function buildPdfReportWithImages(items) {
  const pageWidth = 612;
  const pageHeight = 792;
  const isSingle = items.length === 1;
  const renderedImgs = await Promise.all(
    items.map(it => renderAnnotatedHistoryJpeg(it, isSingle ? 960 : 800))
  );

  const perPage = isSingle ? 1 : 2;
  const totalPages = Math.max(1, Math.ceil(items.length / perPage));

  const objects = [null];
  objects[1] = { str: '<< /Type /Catalog /Pages 2 0 R >>' };
  objects[2] = null;
  objects[3] = { str: '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>' };
  objects[4] = { str: '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >>' };

  let nextObj = 5;
  const imgObjByIdx = {};
  renderedImgs.forEach((imgData, idx) => {
    if (imgData) {
      const objId = nextObj++;
      imgObjByIdx[idx] = { objId, ...imgData };
      objects[objId] = {
        head: `<< /Type /XObject /Subtype /Image /Width ${imgData.width} /Height ${imgData.height} /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length ${imgData.bytes.byteLength} >>\nstream\n`,
        bytes: imgData.bytes,
        tail: '\nendstream'
      };
    }
  });

  const drawScanHeaderBar = (cmds, x, topY, w, h, leftTitle, rightMeta) => {
    cmds.push(`0.94 0.97 0.98 rg ${x} ${topY - h} ${w} ${h} re f`);
    cmds.push(`0.05 0.58 0.53 rg ${x} ${topY - h} 4 ${h} re f`);
    cmds.push(`0.82 0.88 0.93 RG 0.7 w ${x} ${topY - h} m ${x + w} ${topY - h} l S`);
    const textY = topY - h + Math.round((h - 9) / 2);
    cmds.push(`0.06 0.14 0.24 rg BT /F2 10.5 Tf ${x + 12} ${textY} Td (${pdfAscii(leftTitle)}) Tj ET`);
    const metaX = x + w - Math.min(220, rightMeta.length * 5.3 + 14);
    cmds.push(`0.30 0.40 0.50 rg BT /F2 9 Tf ${metaX.toFixed(1)} ${textY} Td (${pdfAscii(rightMeta)}) Tj ET`);
  };

  const pageObjNums = [];
  for (let p = 0; p < totalPages; p++) {
    const slice = items.slice(p * perPage, (p + 1) * perPage);
    const cmds = [];
    const xObjRefs = [];

    // Page header
    cmds.push('0.06 0.14 0.24 rg');
    cmds.push('BT /F2 18 Tf 44 748 Td (FruitScan Inspection Report) Tj ET');
    const subLine = isSingle
      ? `Generated: ${new Date().toLocaleString()}`
      : `Generated: ${new Date().toLocaleString()}   |   Total Scans: ${items.length}   |   Page ${p + 1} of ${totalPages}`;
    cmds.push(`0.36 0.45 0.55 rg BT /F1 9.5 Tf 44 730 Td (${pdfAscii(subLine)}) Tj ET`);
    cmds.push('0.05 0.58 0.53 RG 1.4 w 44 718 m 568 718 l S');

    if (isSingle) {
      const item = slice[0];
      const imgRec = imgObjByIdx[0];
      const cardX = 44;
      const cardW = 524;
      const cardTop = 698;
      const cardBottom = 84;

      // Card container
      cmds.push(`1.00 1.00 1.00 rg ${cardX} ${cardBottom} ${cardW} ${cardTop - cardBottom} re f`);
      cmds.push(`0.82 0.87 0.92 RG 0.8 w ${cardX} ${cardBottom} ${cardW} ${cardTop - cardBottom} re S`);

      const dateStr = new Date(item.timestamp).toLocaleString();
      const modelStr = MODEL_NAMES[item.model] || item.model || 'Unknown Model';
      const speedMs = Math.round(Number(item.latencyMs || 0));
      drawScanHeaderBar(cmds, cardX, cardTop, cardW, 34, dateStr, `Model: ${modelStr}`);

      // Crisp bounding-box photo centered without dark letterboxing voids
      const photoZoneX = cardX + 18;
      const photoZoneW = cardW - 36;
      const photoZoneH = 290;
      const photoZoneBottom = cardTop - 50 - photoZoneH;
      if (imgRec) {
        const imName = `Im${imgRec.objId}`;
        xObjRefs.push(`/${imName} ${imgRec.objId} 0 R`);
        const sc = Math.min(photoZoneW / imgRec.width, photoZoneH / imgRec.height);
        const drawW = imgRec.width * sc;
        const drawH = imgRec.height * sc;
        const drawX = photoZoneX + (photoZoneW - drawW) / 2;
        const drawY = photoZoneBottom + (photoZoneH - drawH) / 2;
        cmds.push(`q ${drawW.toFixed(2)} 0 0 ${drawH.toFixed(2)} ${drawX.toFixed(2)} ${drawY.toFixed(2)} cm /${imName} Do Q`);
        cmds.push(`0.80 0.86 0.91 RG 0.8 w ${drawX.toFixed(2)} ${drawY.toFixed(2)} ${drawW.toFixed(2)} ${drawH.toFixed(2)} re S`);
      }

      // 3 KPI Summary cards
      const kpiTop = photoZoneBottom - 16;
      const kpiH = 52;
      const kpiGap = 12;
      const kpiW = (photoZoneW - kpiGap * 2) / 3;
      const totalFruits = item.totalCount ?? 0;
      const confStr = `${formatConfPct(item.confidence)}%`;
      const kpis = [
        { label: 'DETECTED FRUITS', val: `${totalFruits} ${totalFruits === 1 ? 'Fruit' : 'Fruits'}`, rgb: '0.06 0.14 0.24' },
        { label: 'AVERAGE CONFIDENCE', val: confStr, rgb: '0.05 0.55 0.50' },
        { label: 'PROCESSING SPEED', val: `${speedMs} ms`, rgb: '0.18 0.32 0.48' }
      ];
      kpis.forEach((k, idx) => {
        const kx = photoZoneX + idx * (kpiW + kpiGap);
        const ky = kpiTop - kpiH;
        cmds.push(`0.97 0.98 1.00 rg ${kx.toFixed(1)} ${ky} ${kpiW.toFixed(1)} ${kpiH} re f`);
        cmds.push(`0.84 0.89 0.94 RG 0.7 w ${kx.toFixed(1)} ${ky} ${kpiW.toFixed(1)} ${kpiH} re S`);
        cmds.push(`0.42 0.50 0.60 rg BT /F2 8 Tf ${(kx + 12).toFixed(1)} ${kpiTop - 18} Td (${k.label}) Tj ET`);
        cmds.push(`${k.rgb} rg BT /F2 14 Tf ${(kx + 12).toFixed(1)} ${kpiTop - 39} Td (${pdfAscii(k.val)}) Tj ET`);
      });

      // Clean Per-Fruit Breakdown table
      const tableTop = kpiTop - kpiH - 22;
      cmds.push(`0.14 0.22 0.32 rg BT /F2 10 Tf ${photoZoneX} ${tableTop} Td (PER-FRUIT BREAKDOWN) Tj ET`);
      const headerY = tableTop - 22;
      cmds.push(`0.94 0.96 0.98 rg ${photoZoneX} ${headerY} ${photoZoneW} 18 re f`);
      cmds.push(`0.38 0.46 0.56 rg BT /F2 8.5 Tf ${photoZoneX + 12} ${headerY + 6} Td (FRUIT TYPE) Tj ET`);
      cmds.push(`0.38 0.46 0.56 rg BT /F2 8.5 Tf ${photoZoneX + 240} ${headerY + 6} Td (COUNT) Tj ET`);
      cmds.push(`0.38 0.46 0.56 rg BT /F2 8.5 Tf ${photoZoneX + 350} ${headerY + 6} Td (AVG CONFIDENCE) Tj ET`);

      const rows = getFruitBreakdownForReport(item);
      rows.forEach((r, idx) => {
        const ry = headerY - 26 - idx * 28;
        if (r.count > 0) {
          cmds.push(`0.96 0.99 0.99 rg ${photoZoneX} ${ry} ${photoZoneW} 26 re f`);
        }
        cmds.push(`0.88 0.91 0.95 RG 0.6 w ${photoZoneX} ${ry} m ${photoZoneX + photoZoneW} ${ry} l S`);
        cmds.push(`${r.rgb} rg ${photoZoneX + 12} ${ry + 9} 8 8 re f`);
        const nameRgb = r.count > 0 ? '0.06 0.14 0.24' : '0.45 0.53 0.62';
        cmds.push(`${nameRgb} rg BT /F2 10 Tf ${photoZoneX + 28} ${ry + 9} Td (${pdfAscii(r.name)}) Tj ET`);
        cmds.push(`${nameRgb} rg BT /F2 10 Tf ${photoZoneX + 248} ${ry + 9} Td (${r.count}) Tj ET`);
        const avgRgb = r.count > 0 ? '0.05 0.52 0.48' : '0.52 0.58 0.66';
        cmds.push(`${avgRgb} rg BT /F2 10 Tf ${photoZoneX + 358} ${ry + 9} Td (${pdfAscii(r.avgPct)}) Tj ET`);
      });
    } else {
      // Multi-scan layout: 2 spacious, well-aligned cards per page
      slice.forEach((item, localIdx) => {
        const globalIdx = p * perPage + localIdx;
        const cardX = 44;
        const cardW = 524;
        const cardH = 304;
        const cardTop = 700 - localIdx * 324;
        const cardBottom = cardTop - cardH;

        cmds.push(`1.00 1.00 1.00 rg ${cardX} ${cardBottom} ${cardW} ${cardH} re f`);
        cmds.push(`0.82 0.87 0.92 RG 0.8 w ${cardX} ${cardBottom} ${cardW} ${cardH} re S`);

        const dateStr = new Date(item.timestamp).toLocaleString();
        const modelStr = MODEL_NAMES[item.model] || item.model || 'Unknown';
        const speedMs = Math.round(Number(item.latencyMs || 0));
        drawScanHeaderBar(cmds, cardX, cardTop, cardW, 28, `#${globalIdx + 1}   ${dateStr}`, `${modelStr}  |  ${speedMs} ms`);

        // Left: Annotated photo centered cleanly without black bars
        const imgRec = imgObjByIdx[globalIdx];
        const photoZoneX = cardX + 14;
        const photoZoneW = 248;
        const photoZoneH = 246;
        const photoZoneBottom = cardBottom + 14;
        if (imgRec) {
          const imName = `Im${imgRec.objId}`;
          xObjRefs.push(`/${imName} ${imgRec.objId} 0 R`);
          const sc = Math.min(photoZoneW / imgRec.width, photoZoneH / imgRec.height);
          const drawW = imgRec.width * sc;
          const drawH = imgRec.height * sc;
          const drawX = photoZoneX + (photoZoneW - drawW) / 2;
          const drawY = photoZoneBottom + (photoZoneH - drawH) / 2;
          cmds.push(`q ${drawW.toFixed(2)} 0 0 ${drawH.toFixed(2)} ${drawX.toFixed(2)} ${drawY.toFixed(2)} cm /${imName} Do Q`);
          cmds.push(`0.80 0.86 0.91 RG 0.7 w ${drawX.toFixed(2)} ${drawY.toFixed(2)} ${drawW.toFixed(2)} ${drawH.toFixed(2)} re S`);
        }

        // Right column: Clean metrics + 4-row per-fruit table
        const rx = cardX + 278;
        const rw = cardW - 294;
        const statTop = cardTop - 42;
        const statH = 44;
        const statGap = 10;
        const statW = (rw - statGap) / 2;
        const totalFruits = item.totalCount ?? 0;
        const confStr = `${formatConfPct(item.confidence)}%`;

        [
          { label: 'DETECTED', val: `${totalFruits} ${totalFruits === 1 ? 'Fruit' : 'Fruits'}`, rgb: '0.06 0.14 0.24' },
          { label: 'AVG CONFIDENCE', val: confStr, rgb: '0.05 0.55 0.50' }
        ].forEach((s, i) => {
          const sx = rx + i * (statW + statGap);
          const sy = statTop - statH;
          cmds.push(`0.97 0.98 1.00 rg ${sx.toFixed(1)} ${sy} ${statW.toFixed(1)} ${statH} re f`);
          cmds.push(`0.84 0.89 0.94 RG 0.6 w ${sx.toFixed(1)} ${sy} ${statW.toFixed(1)} ${statH} re S`);
          cmds.push(`0.42 0.50 0.60 rg BT /F2 7.5 Tf ${(sx + 10).toFixed(1)} ${statTop - 15} Td (${s.label}) Tj ET`);
          cmds.push(`${s.rgb} rg BT /F2 12 Tf ${(sx + 10).toFixed(1)} ${statTop - 33} Td (${pdfAscii(s.val)}) Tj ET`);
        });

        const tblTitleY = statTop - statH - 22;
        cmds.push(`0.20 0.28 0.38 rg BT /F2 8.5 Tf ${rx} ${tblTitleY} Td (PER-FRUIT BREAKDOWN) Tj ET`);
        cmds.push(`0.84 0.89 0.94 RG 0.7 w ${rx} ${tblTitleY - 6} m ${rx + rw} ${tblTitleY - 6} l S`);

        const rows = getFruitBreakdownForReport(item);
        rows.forEach((r, idx) => {
          const rowY = tblTitleY - 30 - idx * 30;
          if (r.count > 0) {
            cmds.push(`0.96 0.99 0.99 rg ${rx} ${rowY - 2} ${rw} 24 re f`);
          }
          cmds.push(`0.90 0.93 0.96 RG 0.5 w ${rx} ${rowY - 2} m ${rx + rw} ${rowY - 2} l S`);
          cmds.push(`${r.rgb} rg ${rx + 4} ${rowY + 6} 7 7 re f`);
          const nameRgb = r.count > 0 ? '0.06 0.14 0.24' : '0.45 0.53 0.62';
          cmds.push(`${nameRgb} rg BT /F2 9.5 Tf ${rx + 18} ${rowY + 6} Td (${pdfAscii(r.name)}) Tj ET`);
          cmds.push(`${nameRgb} rg BT /F2 9.5 Tf ${rx + 136} ${rowY + 6} Td (${r.count}) Tj ET`);
          const avgRgb = r.count > 0 ? '0.05 0.52 0.48' : '0.52 0.58 0.66';
          cmds.push(`${avgRgb} rg BT /F2 9 Tf ${rx + 178} ${rowY + 6} Td (${pdfAscii(r.avgPct)}) Tj ET`);
        });
      });
    }

    // Footer
    cmds.push('0.86 0.90 0.94 RG 0.6 w 44 48 m 568 48 l S');
    cmds.push('0.45 0.53 0.62 rg BT /F1 8.5 Tf 44 33 Td (FruitScan Automated Recognition Report) Tj ET');
    cmds.push(`0.45 0.53 0.62 rg BT /F1 8.5 Tf 516 33 Td (${pdfAscii(`Page ${p + 1} of ${totalPages}`)}) Tj ET`);

    const streamStr = cmds.join('\n');
    const pageObjId = nextObj++;
    const contentObjId = nextObj++;
    pageObjNums.push(pageObjId);

    const xObjDict = xObjRefs.length ? ` /XObject << ${xObjRefs.join(' ')} >>` : '';
    objects[pageObjId] = {
      str: `<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ${pageWidth} ${pageHeight}] /Resources << /Font << /F1 3 0 R /F2 4 0 R >>${xObjDict} >> /Contents ${contentObjId} 0 R >>`
    };
    objects[contentObjId] = {
      str: `<< /Length ${streamStr.length} >>\nstream\n${streamStr}\nendstream`
    };
  }

  objects[2] = {
    str: `<< /Type /Pages /Kids [${pageObjNums.map(n => `${n} 0 R`).join(' ')}] /Count ${pageObjNums.length} >>`
  };

  const parts = [];
  let byteOffset = 0;
  const pushStr = (s) => {
    parts.push(s);
    byteOffset += s.length;
  };
  const pushBytes = (u8) => {
    parts.push(u8);
    byteOffset += u8.byteLength;
  };

  pushStr('%PDF-1.4\n%\xE2\xE3\xCF\xD3\n');
  // Header comment above uses 4 raw high bytes so adjust with Uint8Array for exact ASCII+binary alignment
  parts.length = 0;
  byteOffset = 0;
  pushStr('%PDF-1.4\n');
  pushBytes(new Uint8Array([0x25, 0xE2, 0xE3, 0xCF, 0xD3, 0x0A]));

  const offsets = [0];
  for (let i = 1; i < objects.length; i++) {
    offsets[i] = byteOffset;
    pushStr(`${i} 0 obj\n`);
    const obj = objects[i];
    if (obj.bytes) {
      pushStr(obj.head);
      pushBytes(obj.bytes);
      pushStr(obj.tail);
    } else {
      pushStr(obj.str);
    }
    pushStr('\nendobj\n');
  }

  const xrefOffset = byteOffset;
  pushStr(`xref\n0 ${objects.length}\n0000000000 65535 f \n`);
  for (let i = 1; i < objects.length; i++) {
    pushStr(`${String(offsets[i]).padStart(10, '0')} 00000 n \n`);
  }
  pushStr(`trailer\n<< /Size ${objects.length} /Root 1 0 R >>\nstartxref\n${xrefOffset}\n%%EOF`);

  return new Blob(parts, { type: 'application/pdf' });
}

async function exportHistoryAsPdf(customItems = null) {
  const items = Array.isArray(customItems) && customItems.length ? customItems : getFilteredHistoryItems();
  if (!items.length) {
    showToast('No history available to export', 'error');
    return;
  }
  const pdfBlob = await buildPdfReportWithImages(items);
  triggerFileDownload(pdfBlob, `fruitscan_history_${Date.now()}.pdf`);
  showToast(`Exported ${items.length} scan(s) with bounding-box photos as PDF`, 'success');
}

function bindExportDropdownMenu({ wrapId, toggleId, menuId, csvId, pdfId, getItems }) {
  const wrap = document.getElementById(wrapId);
  const toggleBtn = document.getElementById(toggleId);
  const menu = document.getElementById(menuId);
  const btnCsv = document.getElementById(csvId);
  const btnPdf = document.getElementById(pdfId);
  if (!wrap || !toggleBtn || !menu) return;

  const closeMenu = () => {
    menu.classList.add('hidden');
    toggleBtn.setAttribute('aria-expanded', 'false');
  };

  toggleBtn.addEventListener('click', (e) => {
    e.stopPropagation();
    const willOpen = menu.classList.contains('hidden');
    document.querySelectorAll('.export-dropdown-menu').forEach(m => m.classList.add('hidden'));
    menu.classList.toggle('hidden', !willOpen);
    toggleBtn.setAttribute('aria-expanded', String(willOpen));
  });

  document.addEventListener('click', (e) => {
    if (!wrap.contains(e.target)) closeMenu();
  });

  btnCsv?.addEventListener('click', () => {
    closeMenu();
    exportHistoryAsCsv(getItems());
  });

  btnPdf?.addEventListener('click', () => {
    closeMenu();
    exportHistoryAsPdf(getItems());
  });
}

(function setupExportDropdown() {
  bindExportDropdownMenu({
    wrapId: 'exportDropdown',
    toggleId: 'btnExportDropdown',
    menuId: 'exportDropdownMenu',
    csvId: 'btnExportCsv',
    pdfId: 'btnExportPdf',
    getItems: () => getFilteredHistoryItems()
  });

  bindExportDropdownMenu({
    wrapId: 'detailExportDropdown',
    toggleId: 'btnDetailExportDropdown',
    menuId: 'detailExportDropdownMenu',
    csvId: 'btnDetailExportCsv',
    pdfId: 'btnDetailExportPdf',
    getItems: () => {
      const item = state.history.find(h => h.id === state.inspectedHistoryId);
      return item ? [item] : [];
    }
  });

  bindExportDropdownMenu({
    wrapId: 'compExportDropdown',
    toggleId: 'btnCompExportDropdown',
    menuId: 'compExportDropdownMenu',
    csvId: 'btnCompExportCsv',
    pdfId: 'btnCompExportPdf',
    getItems: () => state.latestCompareHistoryItems || []
  });
})();

// -----------------------------------------------------------------------------
// Live Camera / Webcam Handling
// -----------------------------------------------------------------------------
function setupWebcamModal() {
  const modal = document.getElementById('webcamModal');
  const btnOpen = document.getElementById('btnOpenCamera');
  const btnClose = document.getElementById('btnModalClose');
  const btnCapture = document.getElementById('btnCaptureFrame');
  const btnSwitch = document.getElementById('btnSwitchCamera');
  const video = document.getElementById('webcamVideo');

  btnOpen.addEventListener('click', async () => {
    modal.classList.remove('hidden');
    await startCamera();
  });

  btnClose.addEventListener('click', () => {
    stopCamera();
    modal.classList.add('hidden');
  });

  btnSwitch.addEventListener('click', async () => {
    state.currentCameraFacing = state.currentCameraFacing === 'environment' ? 'user' : 'environment';
    await startCamera();
  });

  btnCapture.addEventListener('click', () => {
    if (!video.videoWidth) {
      showToast('Camera is not ready yet', 'error');
      return;
    }

    const snapCanvas = document.createElement('canvas');
    snapCanvas.width = video.videoWidth;
    snapCanvas.height = video.videoHeight;
    const sctx = snapCanvas.getContext('2d');
    sctx.drawImage(video, 0, 0);

    snapCanvas.toBlob((blob) => {
      stopCamera();
      modal.classList.add('hidden');
      if (blob) {
        handleFileSelected(new File([blob], `camera_${Date.now()}.jpg`, { type: 'image/jpeg' }));
      }
    }, 'image/jpeg', 0.95);
  });
}

async function startCamera() {
  const video = document.getElementById('webcamVideo');
  stopCamera();

  try {
    const stream = await navigator.mediaDevices.getUserMedia({
      video: {
        facingMode: state.currentCameraFacing,
        width: { ideal: 1280 },
        height: { ideal: 720 }
      },
      audio: false
    });
    state.webcamStream = stream;
    video.srcObject = stream;
  } catch (err) {
    console.error('Camera access error:', err);
    showToast('Camera access denied or unavailable: ' + err.message, 'error');
  }
}

function stopCamera() {
  if (state.webcamStream) {
    state.webcamStream.getTracks().forEach(track => track.stop());
    state.webcamStream = null;
  }
  const video = document.getElementById('webcamVideo');
  if (video) video.srcObject = null;
}

// -----------------------------------------------------------------------------
// Settings & Preferences (Theme, Text Size, Contrast & Display Options)
// -----------------------------------------------------------------------------
const SPEED_MODE_DESCRIPTIONS = {
  fast: 'Fast: 512px input cap with single-pass inference for quicker CPU scans.',
  balanced: 'Balanced: Standard ONNX resolution (640–800px) with multi-fruit scene pass.',
  high_detail: 'High Detail: Higher input resolution (800–960px) to sharpen small or dense fruits.'
};

function syncThresholdControlsUI(val) {
  const numVal = Number(val || 0.50);
  const pct = Math.round(numVal * 100);
  const threshDropdown = document.getElementById('confidenceThresholdDropdown');
  const threshText = document.getElementById('confidenceThresholdTriggerText');
  const threshMenu = document.getElementById('confidenceThresholdMenu');

  if (threshDropdown) threshDropdown.setAttribute('data-threshold', numVal.toFixed(2));
  if (threshText) threshText.textContent = `Threshold: ${pct}%`;
  if (threshMenu) {
    threshMenu.querySelectorAll('.threshold-option').forEach((opt) => {
      const isActive = Math.abs(parseFloat(opt.dataset.threshold) - numVal) < 0.005;
      opt.classList.toggle('active', isActive);
      opt.setAttribute('aria-selected', isActive ? 'true' : 'false');
    });
  }

  document.querySelectorAll('#settingDefaultThreshGroup .seg-btn').forEach((btn) => {
    const btnVal = parseFloat(btn.dataset.threshold);
    btn.classList.toggle('active', !Number.isNaN(btnVal) && Math.abs(btnVal - numVal) < 0.005);
  });
}

function applyDisplayPreferences() {
  document.body.classList.toggle('light-mode', state.theme === 'light');
  document.body.classList.toggle('text-large', state.textSize === 'large');
  document.body.classList.toggle('text-xlarge', state.textSize === 'xlarge');
  document.body.classList.toggle('high-contrast', Boolean(state.highContrast));

  document.querySelectorAll('#settingThemeGroup .seg-btn').forEach(btn => {
    btn.classList.toggle('active', btn.dataset.theme === state.theme);
  });
  document.querySelectorAll('#settingTextSizeGroup .seg-btn').forEach(btn => {
    btn.classList.toggle('active', btn.dataset.textSize === state.textSize);
  });
  document.querySelectorAll('#settingSpeedModeGroup .seg-btn').forEach(btn => {
    btn.classList.toggle('active', btn.dataset.speed === state.speedMode);
  });

  const speedDesc = document.getElementById('settingSpeedDesc');
  if (speedDesc) {
    speedDesc.textContent = SPEED_MODE_DESCRIPTIONS[state.speedMode] || SPEED_MODE_DESCRIPTIONS.balanced;
  }

  const chkHC = document.getElementById('settingHighContrast');
  if (chkHC) chkHC.checked = Boolean(state.highContrast);

  const chkBoxes = document.getElementById('settingShowBoxes');
  if (chkBoxes) chkBoxes.checked = Boolean(state.showBoxes);

  const btnToggleBoxes = document.getElementById('btnToggleBoxes');
  const boxesToggleText = document.getElementById('boxesToggleText');
  if (btnToggleBoxes) btnToggleBoxes.classList.toggle('active', state.showBoxes);
  if (boxesToggleText) boxesToggleText.textContent = state.showBoxes ? 'Boxes ON' : 'Boxes OFF';

  const chkConf = document.getElementById('settingShowLabelConf');
  if (chkConf) chkConf.checked = Boolean(state.showLabelConfidence);

  const chkAutoSave = document.getElementById('settingAutoSaveHistory');
  if (chkAutoSave) chkAutoSave.checked = state.autoSaveHistory !== false;

  syncThresholdControlsUI(state.confidenceThreshold);
}

function showSettingsFeedback() {
  const toast = document.getElementById('settingsSaveToast');
  if (toast) {
    toast.classList.remove('hidden');
    clearTimeout(toast._hideTimer);
    toast._hideTimer = setTimeout(() => toast.classList.add('hidden'), 1800);
  }
}

function loadSavedPreferences() {
  state.theme = localStorage.getItem('fruitscan_theme') === 'light' ? 'light' : 'dark';

  const savedSize = localStorage.getItem('fruitscan_text_size');
  state.textSize = (savedSize === 'large' || savedSize === 'xlarge') ? savedSize : 'normal';

  state.highContrast = localStorage.getItem('fruitscan_high_contrast') === 'true';

  const savedBoxes = localStorage.getItem('fruitscan_show_boxes');
  state.showBoxes = savedBoxes === null ? true : savedBoxes === 'true';

  const savedLabelConf = localStorage.getItem('fruitscan_show_label_conf');
  state.showLabelConfidence = savedLabelConf === null ? true : savedLabelConf === 'true';

  const savedSpeed = localStorage.getItem('fruitscan_speed_mode');
  state.speedMode = (savedSpeed === 'fast' || savedSpeed === 'high_detail') ? savedSpeed : 'balanced';

  const savedAutoSave = localStorage.getItem('fruitscan_auto_save');
  state.autoSaveHistory = savedAutoSave === null ? true : savedAutoSave === 'true';

  const savedThresh = parseFloat(localStorage.getItem('fruitscan_confidence_threshold'));
  if ([0.25, 0.50, 0.75, 1.0].some(v => Math.abs(v - savedThresh) < 0.005)) {
    state.confidenceThreshold = savedThresh;
  } else {
    state.confidenceThreshold = 0.50;
  }

  // Ensure no default model architecture is auto-selected on startup
  localStorage.removeItem('fruitscan_default_arch');
  state.selectedModel = null;
  document.querySelectorAll('.arch-btn').forEach(btn => btn.classList.remove('active'));

  applyDisplayPreferences();
}

function setupSettingsHandlers() {
  document.querySelectorAll('#settingThemeGroup .seg-btn').forEach(btn => {
    btn.addEventListener('click', () => {
      state.theme = btn.dataset.theme === 'light' ? 'light' : 'dark';
      localStorage.setItem('fruitscan_theme', state.theme);
      applyDisplayPreferences();
      showSettingsFeedback();
    });
  });

  document.querySelectorAll('#settingTextSizeGroup .seg-btn').forEach(btn => {
    btn.addEventListener('click', () => {
      const sz = btn.dataset.textSize;
      state.textSize = (sz === 'large' || sz === 'xlarge') ? sz : 'normal';
      localStorage.setItem('fruitscan_text_size', state.textSize);
      applyDisplayPreferences();
      showSettingsFeedback();
    });
  });

  document.querySelectorAll('#settingDefaultThreshGroup .seg-btn').forEach(btn => {
    btn.addEventListener('click', () => {
      const nextVal = parseFloat(btn.dataset.threshold);
      if (!Number.isNaN(nextVal)) {
        state.confidenceThreshold = nextVal;
        localStorage.setItem('fruitscan_confidence_threshold', nextVal.toString());
        applyDisplayPreferences();
        showSettingsFeedback();
      }
    });
  });

  document.querySelectorAll('#settingSpeedModeGroup .seg-btn').forEach(btn => {
    btn.addEventListener('click', () => {
      const sp = btn.dataset.speed;
      state.speedMode = (sp === 'fast' || sp === 'high_detail') ? sp : 'balanced';
      localStorage.setItem('fruitscan_speed_mode', state.speedMode);
      applyDisplayPreferences();
      showSettingsFeedback();
    });
  });

  document.getElementById('settingHighContrast')?.addEventListener('change', (e) => {
    state.highContrast = Boolean(e.target.checked);
    localStorage.setItem('fruitscan_high_contrast', state.highContrast.toString());
    applyDisplayPreferences();
    showSettingsFeedback();
  });

  document.getElementById('settingShowBoxes')?.addEventListener('change', (e) => {
    state.showBoxes = Boolean(e.target.checked);
    localStorage.setItem('fruitscan_show_boxes', state.showBoxes.toString());
    applyDisplayPreferences();
    renderCanvas();
    showSettingsFeedback();
  });

  document.getElementById('settingShowLabelConf')?.addEventListener('change', (e) => {
    state.showLabelConfidence = Boolean(e.target.checked);
    localStorage.setItem('fruitscan_show_label_conf', state.showLabelConfidence.toString());
    applyDisplayPreferences();
    renderCanvas();
    showSettingsFeedback();
  });

  document.getElementById('settingAutoSaveHistory')?.addEventListener('change', (e) => {
    state.autoSaveHistory = Boolean(e.target.checked);
    localStorage.setItem('fruitscan_auto_save', state.autoSaveHistory.toString());
    applyDisplayPreferences();
    showSettingsFeedback();
  });

  document.getElementById('btnSettingsTestConn')?.addEventListener('click', async () => {
    const btn = document.getElementById('btnSettingsTestConn');
    if (btn) btn.disabled = true;
    await checkBackendHealth();
    if (btn) btn.disabled = false;
    const text = document.getElementById('settingsBackendText')?.textContent || '';
    showToast(text.includes('Offline') ? 'Inference backend unreachable' : `Connected: ${text}`, text.includes('Offline') ? 'error' : 'success');
  });

  document.getElementById('btnSettingsClearHistory')?.addEventListener('click', async () => {
    const ok = await showConfirmModal({
      title: 'Clear Scan History',
      message: 'Are you sure you want to clear all saved scan history from this browser?',
      confirmText: 'Clear History',
      confirmTone: 'danger'
    });
    if (ok) {
      state.history = [];
      localStorage.removeItem('fruitscan_history');
      clearOriginalScanImages();
      updateHistoryCounter();
      renderHistoryList();
      showToast('Scan history cleared', 'success');
    }
  });

  document.getElementById('btnResetSettings')?.addEventListener('click', () => {
    state.theme = 'dark';
    state.textSize = 'normal';
    state.highContrast = false;
    state.showBoxes = true;
    state.showLabelConfidence = true;
    state.confidenceThreshold = 0.50;
    state.speedMode = 'balanced';
    state.autoSaveHistory = true;

    localStorage.removeItem('fruitscan_theme');
    localStorage.removeItem('fruitscan_text_size');
    localStorage.removeItem('fruitscan_high_contrast');
    localStorage.removeItem('fruitscan_show_boxes');
    localStorage.removeItem('fruitscan_show_label_conf');
    localStorage.removeItem('fruitscan_confidence_threshold');
    localStorage.removeItem('fruitscan_speed_mode');
    localStorage.removeItem('fruitscan_auto_save');

    applyDisplayPreferences();
    renderCanvas();
    showSettingsFeedback();
    showToast('Settings reset to defaults', 'info');
  });

  document.getElementById('btnRefreshModelsStatus')?.addEventListener('click', () => {
    fetchModelsStatus();
  });
}

// -----------------------------------------------------------------------------
// Backend Health & Model Checkpoint Verification
// -----------------------------------------------------------------------------
async function checkBackendHealth() {
  const dot = document.getElementById('backendDot');
  const text = document.getElementById('backendStatusText');
  const subtext = document.getElementById('backendSubtext');
  const chip = document.getElementById('systemStatusChip');
  const hdrDot = document.getElementById('headerBackendDot');
  const hdrText = document.getElementById('headerBackendText');
  const setDot = document.getElementById('settingsBackendDot');
  const setText = document.getElementById('settingsBackendText');

  try {
    const res = await fetch(`${state.backendUrl}/api/health`);
    if (res.ok) {
      const data = await res.json();
      if (dot) dot.classList.add('online');
      if (text) text.textContent = 'Backend Online';
      if (subtext) subtext.textContent = data.runtime ? `${data.runtime} (${data.device || 'cpu'})` : `${data.device || 'PyTorch CPU'}`;
      if (chip) {
        chip.querySelector('span:last-child').textContent = 'System Active';
        chip.querySelector('.status-dot').classList.add('online');
      }
      if (hdrDot) hdrDot.classList.add('online');
      if (hdrText) hdrText.textContent = `ONNX Ready (${data.models_count ?? 9})`;
      if (setDot) setDot.classList.add('online');
      if (setText) {
        const dev = data.device ? data.device.toUpperCase() : 'CPU';
        setText.textContent = `Online · ${data.runtime || 'ONNX Runtime'} (${dev}, ${data.models_count ?? 9} models)`;
      }
      fetchPublicSystemConfig();
    } else {
      throw new Error(`HTTP ${res.status}`);
    }
  } catch (err) {
    if (dot) dot.classList.remove('online');
    if (text) text.textContent = 'Backend Offline';
    if (subtext) subtext.textContent = 'Check server.py';
    if (chip) {
      chip.querySelector('span:last-child').textContent = 'Backend Offline';
      chip.querySelector('.status-dot').classList.remove('online');
    }
    if (hdrDot) hdrDot.classList.remove('online');
    if (hdrText) hdrText.textContent = 'ONNX Offline';
    if (setDot) setDot.classList.remove('online');
    if (setText) setText.textContent = 'Offline · Start backend/server.py';
  }
}

async function fetchPublicSystemConfig() {
  try {
    const res = await fetch(`${state.backendUrl}/api/system/config`);
    if (!res.ok) return;
    const payload = await res.json();
    const cfg = payload?.config;
    if (!cfg) return;

    const banner = document.getElementById('systemNoticeBanner');
    const badge = document.getElementById('systemNoticeBadge');
    const msg = document.getElementById('systemNoticeText');
    const isMaint = Boolean(cfg.maintenance_mode);
    const notice = (cfg.system_notice || '').trim();

    if (banner && badge && msg) {
      if (isMaint || notice) {
        banner.classList.remove('hidden');
        banner.classList.toggle('is-maintenance', isMaint);
        badge.textContent = isMaint ? 'Maintenance' : 'Admin Notice';
        msg.textContent = isMaint
          ? (notice || 'Inference engine is temporarily paused by System Admin for maintenance.')
          : notice;
      } else {
        banner.classList.add('hidden');
      }
    }

    const enabled = cfg.enabled_models || {};
    document.querySelectorAll('.arch-btn[data-model]').forEach((btn) => {
      const mKey = btn.dataset.model;
      const isAllowed = !isMaint && enabled[mKey] !== false;
      btn.disabled = !isAllowed;
      btn.classList.toggle('admin-disabled', !isAllowed);
      if (!isAllowed && state.selectedModel === mKey) {
        state.selectedModel = null;
        btn.classList.remove('active');
      }
    });

    const cmpBtn = document.getElementById('btnArchCompare');
    if (cmpBtn) {
      const anyEnabled = ['mobilenet_v3', 'efficientnet_b0', 'resnet50'].some((k) => enabled[k] !== false);
      cmpBtn.disabled = isMaint || !anyEnabled;
    }

    // Apply Admin defaults when user has not explicitly saved local overrides
    if (localStorage.getItem('fruitscan_confidence_threshold') === null && typeof cfg.default_threshold === 'number') {
      state.confidenceThreshold = cfg.default_threshold;
      syncThresholdControlsUI(state.confidenceThreshold);
    }
    if (localStorage.getItem('fruitscan_speed_mode') === null && cfg.default_speed_mode) {
      state.speedMode = cfg.default_speed_mode;
      applyDisplayPreferences();
    }
  } catch (err) {
    // Silent fallback when config endpoint is unavailable
  }
}

// Ground-Truth Model Evaluation Metrics (120 Images, 822 GT Boxes)
const MODEL_EVALUATION_METRICS = [
  {
    key: 'mobilenet_v3',
    cls: 'mob',
    name: 'MobileNetV3',
    avgLatencyMs: 66.4,
    overall: {
      gt: 822, tp: 335, fp: 158, fn: 487,
      precision: 67.95, recall: 40.75, f1: 50.95, accuracy: 34.18, imageAcc: 55.00, avgConf: 81.94
    },
    categories: [
      { category: 'Watermelon', gt: 32, tp: 17, fp: 1, fn: 15, precision: 94.44, recall: 53.12, f1: 68.00, accuracy: 51.52, imageAcc: 50.00, avgConf: 82.06 },
      { category: 'Dragon Fruit', gt: 136, tp: 41, fp: 91, fn: 95, precision: 31.06, recall: 30.15, f1: 30.60, accuracy: 18.06, imageAcc: 73.33, avgConf: 68.03 },
      { category: 'Kiwi', gt: 227, tp: 165, fp: 36, fn: 62, precision: 82.09, recall: 72.69, f1: 77.10, accuracy: 62.74, imageAcc: 83.33, avgConf: 96.94 },
      { category: 'Orange', gt: 427, tp: 112, fp: 30, fn: 315, precision: 78.87, recall: 26.23, f1: 39.37, accuracy: 24.51, imageAcc: 13.33, avgConf: 73.63 }
    ]
  },
  {
    key: 'efficientnet_b0',
    cls: 'eff',
    name: 'EfficientNet-B0',
    avgLatencyMs: null,
    overall: {
      gt: 822, tp: 431, fp: 206, fn: 391,
      precision: 67.66, recall: 52.43, f1: 59.08, accuracy: 41.93, imageAcc: 72.50, avgConf: 82.82
    },
    categories: [
      { category: 'Watermelon', gt: 32, tp: 32, fp: 22, fn: 0, precision: 59.26, recall: 100.00, f1: 74.42, accuracy: 59.26, imageAcc: 100.00, avgConf: 92.08 },
      { category: 'Dragon Fruit', gt: 136, tp: 102, fp: 158, fn: 34, precision: 39.23, recall: 75.00, f1: 51.52, accuracy: 34.69, imageAcc: 96.67, avgConf: 76.97 },
      { category: 'Kiwi', gt: 227, tp: 196, fp: 16, fn: 31, precision: 92.45, recall: 86.34, f1: 89.29, accuracy: 80.66, imageAcc: 80.00, avgConf: 94.53 },
      { category: 'Orange', gt: 427, tp: 101, fp: 10, fn: 326, precision: 90.99, recall: 23.65, f1: 37.55, accuracy: 23.11, imageAcc: 13.33, avgConf: 69.67 }
    ]
  },
  {
    key: 'resnet50',
    cls: 'res',
    name: 'ResNet50',
    avgLatencyMs: 116.8,
    overall: {
      gt: 822, tp: 661, fp: 149, fn: 161,
      precision: 81.60, recall: 80.41, f1: 81.00, accuracy: 68.07, imageAcc: 70.00, avgConf: 94.01
    },
    categories: [
      { category: 'Watermelon', gt: 32, tp: 32, fp: 13, fn: 0, precision: 71.11, recall: 100.00, f1: 83.12, accuracy: 71.11, imageAcc: 100.00, avgConf: 99.39 },
      { category: 'Dragon Fruit', gt: 136, tp: 105, fp: 88, fn: 31, precision: 54.40, recall: 77.21, f1: 63.83, accuracy: 46.88, imageAcc: 93.33, avgConf: 84.52 },
      { category: 'Kiwi', gt: 227, tp: 185, fp: 13, fn: 42, precision: 93.43, recall: 81.50, f1: 87.06, accuracy: 77.08, imageAcc: 70.00, avgConf: 97.54 },
      { category: 'Orange', gt: 427, tp: 339, fp: 35, fn: 88, precision: 90.64, recall: 79.39, f1: 84.64, accuracy: 73.38, imageAcc: 16.67, avgConf: 96.40 }
    ]
  }
];

function buildOutcomeDonutSvg(tp, fp, fn, f1Pct) {
  const r = 34;
  const circ = 2 * Math.PI * r;
  const total = Math.max(1, tp + fp + fn);
  const segs = [
    { val: tp, color: '#22C55E' },
    { val: fp, color: '#FB7185' },
    { val: fn, color: '#F59E0B' }
  ];

  let offset = 0;
  const circlesHtml = segs.map(s => {
    const len = (s.val / total) * circ;
    const dash = `${len.toFixed(2)} ${(circ - len).toFixed(2)}`;
    const html = `<circle cx="45" cy="45" r="${r}" fill="none" stroke="${s.color}" stroke-width="11" stroke-dasharray="${dash}" stroke-dashoffset="${(-offset).toFixed(2)}" />`;
    offset += len;
    return html;
  }).join('');

  return `
    <div class="eval-pie-wrap" title="TP: ${tp} | FP: ${fp} | FN: ${fn}">
      <svg class="eval-pie-svg" viewBox="0 0 90 90" aria-hidden="true">
        <circle cx="45" cy="45" r="${r}" fill="none" stroke="rgba(148,163,184,0.16)" stroke-width="11" />
        ${circlesHtml}
      </svg>
      <div class="eval-pie-center">
        <span class="eval-pie-val">${f1Pct.toFixed(1)}%</span>
        <span class="eval-pie-lbl">F1</span>
      </div>
    </div>
  `;
}

function renderEvaluationMetricsPage(activeArch = 'resnet50') {
  const cardsEl = document.getElementById('evalOverallCardsGrid');
  const barsEl = document.getElementById('evalFruitBarsList');
  const tbody = document.getElementById('evalDetailTableBody');
  const headingEl = document.getElementById('evalDetailHeading');
  if (!cardsEl || !barsEl || !tbody) return;

  const activeKey = MODEL_EVALUATION_METRICS.some(m => m.key === activeArch) ? activeArch : 'resnet50';
  state.selectedEvalModel = activeKey;

  const bestF1 = Math.max(...MODEL_EVALUATION_METRICS.map(m => m.overall.f1));

  // Part 1: Overall Metrics per Model (3 clean Pie + KPI cards)
  cardsEl.innerHTML = MODEL_EVALUATION_METRICS.map(model => {
    const o = model.overall;
    const isBest = Math.abs(o.f1 - bestF1) < 0.01;
    const isSelected = model.key === activeKey;
    const tagHtml = isBest
      ? '<span class="eval-best-tag">Best Overall</span>'
      : (model.avgLatencyMs != null ? `<span class="eval-speed-tag">${model.avgLatencyMs} ms</span>` : '<span class="eval-speed-tag">Img Acc: 72.5%</span>');

    return `
      <div class="eval-overall-card ${isSelected ? 'active' : ''}" data-eval-card="${model.key}" role="button" tabindex="0">
        <div class="eval-card-head">
          <div class="eval-card-title">${model.name}</div>
          ${tagHtml}
        </div>
        <div class="eval-card-body">
          ${buildOutcomeDonutSvg(o.tp, o.fp, o.fn, o.f1)}
          <div class="eval-card-kpis">
            <div class="eval-kpi-mini">
              <div class="eval-kpi-k">Accuracy</div>
              <div class="eval-kpi-v">${o.accuracy.toFixed(2)}%</div>
            </div>
            <div class="eval-kpi-mini">
              <div class="eval-kpi-k">Precision</div>
              <div class="eval-kpi-v">${o.precision.toFixed(2)}%</div>
            </div>
            <div class="eval-kpi-mini">
              <div class="eval-kpi-k">Recall</div>
              <div class="eval-kpi-v">${o.recall.toFixed(2)}%</div>
            </div>
            <div class="eval-kpi-mini">
              <div class="eval-kpi-k">Image Acc</div>
              <div class="eval-kpi-v">${o.imageAcc.toFixed(1)}%</div>
            </div>
          </div>
        </div>
        <div class="eval-card-foot">
          <span>TP ${o.tp} &middot; FP ${o.fp} &middot; FN ${o.fn}</span>
          <span>Avg Conf: <strong>${o.avgConf.toFixed(2)}%</strong></span>
        </div>
      </div>
    `;
  }).join('');

  cardsEl.querySelectorAll('.eval-overall-card[data-eval-card]').forEach(card => {
    card.addEventListener('click', () => {
      const next = card.dataset.evalCard || 'resnet50';
      state.selectedEvalModel = next;
      document.querySelectorAll('#evalModelFilterGroup .seg-btn').forEach(b => {
        b.classList.toggle('active', b.dataset.evalModel === next);
      });
      renderEvaluationMetricsPage(next);
    });
  });

  // Part 2: Selected Model Per-Fruit Breakdown
  const selected = MODEL_EVALUATION_METRICS.find(m => m.key === activeKey) || MODEL_EVALUATION_METRICS[2];
  const o = selected.overall;

  if (headingEl) {
    headingEl.textContent = `${selected.name} — Per-Fruit Breakdown`;
  }

  barsEl.innerHTML = selected.categories.map(cat => {
    const cfg = FRUIT_CONFIG[cat.category] || { color: '#BEF264' };
    return `
      <div class="eval-fruit-bar-row">
        <div class="eval-fruit-bar-top">
          <span class="eval-fruit-bar-name">
            <span class="fruit-dot" style="background: ${cfg.color};"></span>
            <span>${cat.category}</span>
          </span>
          <span style="color: ${cfg.color};">${cat.f1.toFixed(2)}%</span>
        </div>
        <div class="eval-bar-track">
          <div class="eval-bar-fill" style="width: ${Math.min(100, cat.f1).toFixed(1)}%; background: ${cfg.color};"></div>
        </div>
      </div>
    `;
  }).join('');

  const catRows = selected.categories.map(cat => {
    const cfg = FRUIT_CONFIG[cat.category] || { color: '#BEF264' };
    return `
      <tr>
        <td>
          <span class="fruit-dot" style="background: ${cfg.color}; margin-right: 6px;"></span>
          <strong>${cat.category}</strong>
        </td>
        <td>${cat.tp} / ${cat.fp} / ${cat.fn}</td>
        <td>${cat.precision.toFixed(2)}%</td>
        <td>${cat.recall.toFixed(2)}%</td>
        <td><strong>${cat.f1.toFixed(2)}%</strong></td>
        <td>${cat.accuracy.toFixed(2)}%</td>
        <td>${cat.imageAcc.toFixed(1)}%</td>
        <td>${cat.avgConf.toFixed(2)}%</td>
      </tr>
    `;
  }).join('');

  tbody.innerHTML = `
    ${catRows}
    <tr class="eval-overall-row">
      <td>OVERALL</td>
      <td>${o.tp} / ${o.fp} / ${o.fn}</td>
      <td>${o.precision.toFixed(2)}%</td>
      <td>${o.recall.toFixed(2)}%</td>
      <td>${o.f1.toFixed(2)}%</td>
      <td>${o.accuracy.toFixed(2)}%</td>
      <td>${o.imageAcc.toFixed(1)}%</td>
      <td>${o.avgConf.toFixed(2)}%</td>
    </tr>
  `;
}

function setupEvaluationMetricsUI() {
  const filterGroup = document.getElementById('evalModelFilterGroup');
  if (filterGroup) {
    filterGroup.querySelectorAll('.seg-btn').forEach(btn => {
      btn.addEventListener('click', () => {
        const nextModel = btn.dataset.evalModel || 'resnet50';
        state.selectedEvalModel = nextModel;
        filterGroup.querySelectorAll('.seg-btn').forEach(b => b.classList.toggle('active', b === btn));
        renderEvaluationMetricsPage(nextModel);
      });
    });
  }
  renderEvaluationMetricsPage(state.selectedEvalModel || 'resnet50');
}

async function fetchModelsStatus() {
  try {
    const res = await fetch(`${state.backendUrl}/api/models/status`);
    if (!res.ok) return;
    state.modelsStatusData = await res.json();
  } catch (_) {}
}

// -----------------------------------------------------------------------------
// Farmer Profile Management
// -----------------------------------------------------------------------------
function loadProfileFromStorage() {
  try {
    const raw = localStorage.getItem('fruitscan_profile');
    if (raw) {
      const parsed = JSON.parse(raw);
      state.profile = { ...DEFAULT_PROFILE, ...parsed };
      return;
    }
  } catch (_) {}
  state.profile = { ...DEFAULT_PROFILE };
}

function saveProfileToStorage() {
  try {
    localStorage.setItem('fruitscan_profile', JSON.stringify(state.profile));
  } catch (_) {
    showToast('Profile photo is too large for browser storage. Try a smaller photo.', 'error');
  }
}

function getProfileInitials(name) {
  const clean = (name || '').trim() || 'Farmer';
  const parts = clean.split(/\s+/).filter(Boolean);
  if (parts.length >= 2) {
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }
  return clean.slice(0, 2).toUpperCase();
}

function applyAvatarToSlot(imgEl, initialsEl, avatarUrl, initials) {
  if (imgEl && initialsEl) {
    if (avatarUrl) {
      imgEl.src = avatarUrl;
      imgEl.hidden = false;
      initialsEl.hidden = true;
    } else {
      imgEl.removeAttribute('src');
      imgEl.hidden = true;
      initialsEl.textContent = initials;
      initialsEl.hidden = false;
    }
  }
}

function renderProfileUI() {
  const p = state.profile || DEFAULT_PROFILE;
  const displayName = (p.name || '').trim() || DEFAULT_PROFILE.name;
  const displayFarm = (p.farm || '').trim();
  const initials = getProfileInitials(displayName);

  // Sidebar footer card
  applyAvatarToSlot(
    document.getElementById('sidebarAvatarImg'),
    document.getElementById('sidebarAvatarInitials'),
    p.avatarDataUrl,
    initials
  );
  const sideNameEl = document.getElementById('sidebarProfileName');
  const sideFarmEl = document.getElementById('sidebarProfileFarm');
  if (sideNameEl) sideNameEl.textContent = displayName;
  if (sideFarmEl) {
    sideFarmEl.textContent = displayFarm;
    sideFarmEl.hidden = !displayFarm;
  }

  // Profile page identity preview
  applyAvatarToSlot(
    document.getElementById('profileAvatarPreviewImg'),
    document.getElementById('profileAvatarInitials'),
    p.avatarDataUrl,
    initials
  );
  const prevNameEl = document.getElementById('profilePreviewName');
  const prevFarmEl = document.getElementById('profilePreviewFarm');
  if (prevNameEl) prevNameEl.textContent = displayName;
  if (prevFarmEl) {
    prevFarmEl.textContent = displayFarm;
    prevFarmEl.hidden = !displayFarm;
  }

  const btnRemove = document.getElementById('btnRemoveProfilePhoto');
  if (btnRemove) btnRemove.disabled = !p.avatarDataUrl;

  // Activity stats
  const scansCount = (state.history || []).length;
  const fruitsCount = (state.history || []).reduce((sum, h) => sum + Number(h.totalCount || 0), 0);
  const statScansEl = document.getElementById('profileStatScans');
  const statFruitsEl = document.getElementById('profileStatFruits');
  if (statScansEl) statScansEl.textContent = String(scansCount);
  if (statFruitsEl) statFruitsEl.textContent = String(fruitsCount);

  // Form inputs
  const nameIn = document.getElementById('profileNameInput');
  const farmIn = document.getElementById('profileFarmInput');
  if (nameIn) nameIn.value = p.name || '';
  if (farmIn) farmIn.value = p.farm || '';
}

function resizeProfileAvatarFile(file) {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => {
      const img = new Image();
      img.onload = () => {
        const size = 256;
        const canvas = document.createElement('canvas');
        canvas.width = size;
        canvas.height = size;
        const ctx = canvas.getContext('2d');
        const minSide = Math.min(img.width, img.height);
        const sx = (img.width - minSide) / 2;
        const sy = (img.height - minSide) / 2;
        ctx.drawImage(img, sx, sy, minSide, minSide, 0, 0, size, size);
        resolve(canvas.toDataURL('image/jpeg', 0.88));
      };
      img.onerror = () => reject(new Error('Invalid image file'));
      img.src = reader.result;
    };
    reader.onerror = () => reject(new Error('Failed to read file'));
    reader.readAsDataURL(file);
  });
}

function setupProfileHandlers() {
  const form = document.getElementById('profileForm');
  const photoInput = document.getElementById('profilePhotoInput');
  const btnUpload = document.getElementById('btnUploadProfilePhoto');
  const btnRemove = document.getElementById('btnRemoveProfilePhoto');
  const btnReset = document.getElementById('btnResetProfile');
  const toastEl = document.getElementById('profileSaveToast');

  const flashSaved = () => {
    if (!toastEl) return;
    toastEl.classList.remove('hidden');
    setTimeout(() => toastEl.classList.add('hidden'), 1800);
  };

  if (btnUpload && photoInput) {
    btnUpload.addEventListener('click', () => photoInput.click());
    photoInput.addEventListener('change', async (e) => {
      const file = e.target.files?.[0];
      if (!file) return;
      if (!file.type.startsWith('image/')) {
        showToast('Please select a valid image file.', 'error');
        return;
      }
      try {
        const dataUrl = await resizeProfileAvatarFile(file);
        state.profile.avatarDataUrl = dataUrl;
        saveProfileToStorage();
        renderProfileUI();
        flashSaved();
        showToast('Profile photo updated', 'success');
      } catch (_) {
        showToast('Could not load selected image.', 'error');
      } finally {
        photoInput.value = '';
      }
    });
  }

  if (btnRemove) {
    btnRemove.addEventListener('click', () => {
      state.profile.avatarDataUrl = '';
      saveProfileToStorage();
      renderProfileUI();
      showToast('Profile photo removed', 'info');
    });
  }

  const nameInEl = document.getElementById('profileNameInput');
  const farmInEl = document.getElementById('profileFarmInput');

  if (nameInEl) {
    nameInEl.addEventListener('input', () => {
      const liveName = nameInEl.value.trim() || DEFAULT_PROFILE.name;
      state.profile.name = liveName;
      saveProfileToStorage();
      const initials = getProfileInitials(liveName);
      applyAvatarToSlot(
        document.getElementById('sidebarAvatarImg'),
        document.getElementById('sidebarAvatarInitials'),
        state.profile.avatarDataUrl,
        initials
      );
      applyAvatarToSlot(
        document.getElementById('profileAvatarPreviewImg'),
        document.getElementById('profileAvatarInitials'),
        state.profile.avatarDataUrl,
        initials
      );
      const sideNameEl = document.getElementById('sidebarProfileName');
      const prevNameEl = document.getElementById('profilePreviewName');
      if (sideNameEl) sideNameEl.textContent = liveName;
      if (prevNameEl) prevNameEl.textContent = liveName;
      initGreeting();
    });
  }

  if (farmInEl) {
    farmInEl.addEventListener('input', () => {
      const liveFarm = farmInEl.value.trim();
      state.profile.farm = liveFarm;
      saveProfileToStorage();
      const sideFarmEl = document.getElementById('sidebarProfileFarm');
      const prevFarmEl = document.getElementById('profilePreviewFarm');
      if (sideFarmEl) {
        sideFarmEl.textContent = liveFarm;
        sideFarmEl.hidden = !liveFarm;
      }
      if (prevFarmEl) {
        prevFarmEl.textContent = liveFarm;
        prevFarmEl.hidden = !liveFarm;
      }
    });
  }

  if (form) {
    form.addEventListener('submit', (e) => {
      e.preventDefault();
      state.profile.name = (document.getElementById('profileNameInput')?.value || '').trim() || DEFAULT_PROFILE.name;
      state.profile.farm = (document.getElementById('profileFarmInput')?.value || '').trim();
      saveProfileToStorage();
      renderProfileUI();
      initGreeting();
      flashSaved();
      showToast('Profile saved', 'success');
    });
  }

  if (btnReset) {
    btnReset.addEventListener('click', () => {
      state.profile = { ...DEFAULT_PROFILE };
      saveProfileToStorage();
      renderProfileUI();
      initGreeting();
      showToast('Profile reset to defaults', 'info');
    });
  }
}

// -----------------------------------------------------------------------------
// Centered Confirmation & Prompt Modal Helpers
// -----------------------------------------------------------------------------
function openCenteredDialog({
  title = 'Confirm',
  message = '',
  confirmText = 'Confirm',
  cancelText = 'Cancel',
  confirmTone = 'primary',
  showInput = false,
  defaultValue = '',
  placeholder = ''
} = {}) {
  const modal = document.getElementById('appActionModal');
  if (!modal) {
    if (showInput) return Promise.resolve(window.prompt(message, defaultValue));
    return Promise.resolve(window.confirm(message));
  }

  const titleEl = document.getElementById('appActionModalTitle');
  const msgEl = document.getElementById('appActionModalMsg');
  const inputWrap = document.getElementById('appActionInputWrap');
  const inputEl = document.getElementById('appActionModalInput');
  const btnOk = document.getElementById('appActionModalConfirm');
  const btnCancel = document.getElementById('appActionModalCancel');
  const btnClose = document.getElementById('appActionModalClose');

  if (titleEl) titleEl.textContent = title;
  if (msgEl) msgEl.textContent = message;
  if (btnCancel) btnCancel.textContent = cancelText;
  if (btnOk) {
    btnOk.textContent = confirmText;
    btnOk.className = `btn ${confirmTone === 'danger' ? 'btn-danger' : 'btn-primary'}`;
  }
  if (inputWrap && inputEl) {
    inputWrap.classList.toggle('hidden', !showInput);
    inputEl.value = defaultValue || '';
    inputEl.placeholder = placeholder || '';
  }

  modal.classList.remove('hidden');
  if (showInput && inputEl) {
    setTimeout(() => {
      inputEl.focus();
      inputEl.select();
    }, 20);
  } else if (btnOk) {
    setTimeout(() => btnOk.focus(), 20);
  }

  return new Promise((resolve) => {
    const finish = (val) => {
      modal.classList.add('hidden');
      cleanup();
      resolve(val);
    };
    const onOk = () => finish(showInput ? (inputEl ? inputEl.value : '') : true);
    const onCancel = () => finish(showInput ? null : false);
    const onBackdrop = (e) => {
      if (e.target === modal) onCancel();
    };
    const onKey = (e) => {
      if (e.key === 'Escape') {
        e.preventDefault();
        onCancel();
      } else if (e.key === 'Enter' && (!showInput || document.activeElement === inputEl)) {
        e.preventDefault();
        onOk();
      }
    };
    const cleanup = () => {
      btnOk?.removeEventListener('click', onOk);
      btnCancel?.removeEventListener('click', onCancel);
      btnClose?.removeEventListener('click', onCancel);
      modal.removeEventListener('click', onBackdrop);
      document.removeEventListener('keydown', onKey);
    };

    btnOk?.addEventListener('click', onOk);
    btnCancel?.addEventListener('click', onCancel);
    btnClose?.addEventListener('click', onCancel);
    modal.addEventListener('click', onBackdrop);
    document.addEventListener('keydown', onKey);
  });
}

function showConfirmModal(opts = {}) {
  return openCenteredDialog({ ...opts, showInput: false });
}

function showPromptModal(opts = {}) {
  return openCenteredDialog({ ...opts, showInput: true });
}

window.showConfirmModal = showConfirmModal;
window.showPromptModal = showPromptModal;

// -----------------------------------------------------------------------------
// Toast Notifications
// -----------------------------------------------------------------------------
function showToast(message, type = 'info') {
  const container = document.getElementById('toastContainer');
  if (!container) return;

  const toast = document.createElement('div');
  toast.className = `toast ${type}`;
  toast.textContent = message;

  container.appendChild(toast);
  setTimeout(() => {
    toast.style.opacity = '0';
    toast.style.transition = 'opacity 0.3s ease';
    setTimeout(() => toast.remove(), 300);
  }, 3200);
}
