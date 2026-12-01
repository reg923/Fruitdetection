// =============================================================================
// Farm Manager & Admin Sidebar Views (Single-Page Integration)
// Reuses global `state`, `switchTab`, `showToast`, `triggerFileDownload`,
// and `fetchPublicSystemConfig`.
// =============================================================================

(function () {
  const OPS_MODEL_LABELS = {
    mobilenet_v3: 'MobileNetV3',
    efficientnet_b0: 'EfficientNet-B0',
    resnet50: 'ResNet50'
  };

  const OPS_FRUIT_COLORS = {
    Watermelon: '#22C55E',
    'Dragon Fruit': '#EC4899',
    Kiwi: '#EAB308',
    Orange: '#F97316'
  };

  const opsStoreState = {
    activeTab: 'mgr-overview',
    mgrScope: 'all',
    autoSyncedOnce: false,
    overview: null,
    allScans: [],
    watchNotes: [],
    staff: [],
    modelsStatus: null,
    health: null
  };

  function getActiveTargets() {
    const ht = opsStoreState.overview?.harvest_targets || {};
    const cfg = opsStoreState.overview?.system_config || {};
    const adminAutoFlagPct = Math.round(Number(cfg.auto_flag_below_conf ?? 0.55) * 100);
    return {
      configured: Boolean(ht.configured),
      Watermelon: Number(ht.Watermelon || 0),
      'Dragon Fruit': Number(ht['Dragon Fruit'] || 0),
      Kiwi: Number(ht.Kiwi || 0),
      Orange: Number(ht.Orange || 0),
      minConfAlertPct: ht.min_conf_alert_pct != null ? Number(ht.min_conf_alert_pct) : adminAutoFlagPct
    };
  }

  function esc(val) {
    return String(val ?? '')
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&#39;');
  }

  function fmtTime(iso) {
    if (!iso) return '—';
    const d = new Date(iso);
    if (Number.isNaN(d.getTime())) return iso;
    return d.toLocaleString(undefined, { month: 'short', day: 'numeric', hour: '2-digit', minute: '2-digit' });
  }

  function getBackendBase() {
    return (typeof state !== 'undefined' && state.backendUrl) ? state.backendUrl : 'http://localhost:8000';
  }

  function getActorName() {
    if (typeof state !== 'undefined' && state.activeRole === 'admin') return 'System Admin';
    if (typeof state !== 'undefined' && state.activeRole === 'manager') return 'Farm Manager';
    return (typeof state !== 'undefined' && state.profile?.name) ? state.profile.name : 'Farm Watchman';
  }

  async function apiJson(path, options = {}) {
    const res = await fetch(`${getBackendBase()}${path}`, options);
    if (!res.ok) {
      const err = await res.json().catch(() => ({}));
      throw new Error(err.detail || `HTTP ${res.status}`);
    }
    return res.json();
  }

  function matchesDateScope(iso, scope) {
    if (!scope || scope === 'all') return true;
    const d = new Date(iso);
    if (Number.isNaN(d.getTime())) return false;
    const now = new Date();
    const startToday = new Date(now.getFullYear(), now.getMonth(), now.getDate());
    if (scope === 'today') return d >= startToday;
    if (scope === '7d') {
      const cutoff = new Date(startToday.getTime() - 6 * 86400000);
      return d >= cutoff;
    }
    return true;
  }

  function rowHasFruit(row, fruitName) {
    if (!fruitName) return true;
    const map = {
      Watermelon: row.watermelon_count,
      'Dragon Fruit': row.dragon_fruit_count,
      Kiwi: row.kiwi_count,
      Orange: row.orange_count
    };
    return Number(map[fruitName] || 0) > 0;
  }

  function renderFruitPillsHtml(row) {
    const defs = [
      ['Watermelon', row.watermelon_count, 'wm'],
      ['Dragon Fruit', row.dragon_fruit_count, 'df'],
      ['Kiwi', row.kiwi_count, 'kw'],
      ['Orange', row.orange_count, 'or']
    ];
    const html = defs
      .filter(([, cnt]) => Number(cnt) > 0)
      .map(([name, cnt, cls]) => `<span class="mgr-fruit-pill ${cls}">${esc(name)}: ${cnt}</span>`)
      .join('');
    return html || `<span class="ops-feed-sub">Total: ${row.total_count}</span>`;
  }

  async function syncLocalHistoryToBackend(silent = true) {
    try {
      const entries = (typeof state !== 'undefined' && Array.isArray(state.history) && state.history.length)
        ? state.history
        : JSON.parse(localStorage.getItem('fruitscan_history') || '[]');
      if (!entries.length) {
        if (!silent) showToast('No saved Watchman history scans to sync', 'info');
        return 0;
      }
      const res = await apiJson('/api/ops/scans/sync', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          entries,
          farmer_name: (typeof state !== 'undefined' && state.profile?.name) ? state.profile.name : 'Farm Watchman',
          farm_name: (typeof state !== 'undefined' && state.profile?.farm) ? state.profile.farm : ''
        })
      });
      if (!silent) {
        showToast(res.synced > 0 ? `Synced ${res.synced} Watchman scans` : 'All Watchman scans already up to date', 'success');
      }
      return res.synced || 0;
    } catch (err) {
      if (!silent) showToast(`Sync failed: ${err.message}`, 'error');
      return 0;
    }
  }

  async function refreshAllRoleData(tabKey) {
    if (tabKey) opsStoreState.activeTab = tabKey;
    try {
      if (!opsStoreState.autoSyncedOnce) {
        opsStoreState.autoSyncedOnce = true;
        await syncLocalHistoryToBackend(true);
      }

      const [health, overview, scansRes, watchRes, staffRes, modelsRes] = await Promise.all([
        apiJson('/api/health').catch(() => null),
        apiJson('/api/ops/overview'),
        apiJson('/api/ops/scans?limit=500'),
        apiJson('/api/ops/watch-logs?limit=40').catch(() => ({ watch_logs: [] })),
        apiJson('/api/ops/staff'),
        apiJson('/api/models/status')
      ]);

      opsStoreState.health = health;
      opsStoreState.overview = overview;
      opsStoreState.allScans = scansRes.scans || [];
      opsStoreState.watchNotes = watchRes.watch_logs || [];
      opsStoreState.staff = staffRes.staff || [];
      opsStoreState.modelsStatus = modelsRes;

      renderManagerPane();
      renderAdminPane();
    } catch (err) {
      if (typeof showToast === 'function') {
        showToast(`Sync error: ${err.message}`, 'error');
      }
    }
  }

  function renderCropDonut(fruitTotals, totalFruits) {
    const el = document.getElementById('mgrDonutContainer');
    if (!el) return;
    const entries = Object.entries(fruitTotals);
    if (!totalFruits) {
      el.innerHTML = `<div class="ops-empty-msg" style="width:100%;">No fruit counts recorded in this period yet.</div>`;
      return;
    }

    const r = 48;
    const circ = 2 * Math.PI * r;
    let offset = 0;
    const arcs = entries
      .filter(([, val]) => val > 0)
      .map(([name, val]) => {
        const frac = val / totalFruits;
        const dash = frac * circ;
        const seg = `<circle cx="64" cy="64" r="${r}" fill="none" stroke="${OPS_FRUIT_COLORS[name]}" stroke-width="18" stroke-dasharray="${dash.toFixed(2)} ${circ.toFixed(2)}" stroke-dashoffset="${(-offset).toFixed(2)}" transform="rotate(-90 64 64)" />`;
        offset += dash;
        return seg;
      })
      .join('');

    const legend = entries.map(([name, val]) => {
      const pct = totalFruits > 0 ? ((val / totalFruits) * 100).toFixed(1) : '0.0';
      return `
        <div class="mgr-legend-row">
          <span class="mgr-legend-left">
            <span class="mgr-legend-dot" style="background:${OPS_FRUIT_COLORS[name]}"></span>
            <span>${esc(name)}</span>
          </span>
          <strong>${val} (${pct}%)</strong>
        </div>`;
    }).join('');

    el.innerHTML = `
      <svg width="132" height="132" viewBox="0 0 128 128" aria-label="Harvest share chart">
        <circle cx="64" cy="64" r="${r}" fill="none" stroke="rgba(148,163,184,0.16)" stroke-width="18" />
        ${arcs}
        <text x="64" y="61" text-anchor="middle" fill="currentColor" font-size="16" font-weight="800">${totalFruits}</text>
        <text x="64" y="76" text-anchor="middle" fill="currentColor" opacity="0.7" font-size="10" font-weight="600">FRUITS</text>
      </svg>
      <div class="mgr-legend-list">${legend}</div>`;
  }

  function render7DayTrendChart(allScans) {
    const el = document.getElementById('mgrTrendChart');
    const peakEl = document.getElementById('mgrPeakDayLabel');
    if (!el) return;

    const days = [];
    const now = new Date();
    for (let i = 6; i >= 0; i -= 1) {
      const d = new Date(now.getFullYear(), now.getMonth(), now.getDate() - i);
      const key = d.toISOString().slice(0, 10);
      days.push({
        key,
        label: d.toLocaleDateString(undefined, { weekday: 'short' }),
        total: 0,
        scans: 0
      });
    }
    const dayMap = Object.fromEntries(days.map((d) => [d.key, d]));

    allScans.forEach((r) => {
      const d = new Date(r.timestamp);
      if (Number.isNaN(d.getTime())) return;
      const key = new Date(d.getFullYear(), d.getMonth(), d.getDate()).toISOString().slice(0, 10);
      if (dayMap[key]) {
        dayMap[key].total += Number(r.total_count || 0);
        dayMap[key].scans += 1;
      }
    });

    const maxVal = Math.max(1, ...days.map((d) => d.total));
    const peakDay = days.reduce((best, cur) => (cur.total > best.total ? cur : best), days[0]);
    if (peakEl) {
      peakEl.textContent = peakDay.total > 0 ? `Peak: ${peakDay.label} (${peakDay.total})` : 'Peak: —';
    }

    const bars = days.map((d, idx) => {
      const x = 18 + idx * 52;
      const barH = d.total > 0 ? Math.max(8, Math.round((d.total / maxVal) * 96)) : 3;
      const y = 114 - barH;
      const fill = d.total > 0 ? '#2DD4BF' : 'rgba(148,163,184,0.22)';
      return `
        <g>
          <rect x="${x}" y="${y}" width="32" height="${barH}" rx="6" fill="${fill}" />
          <text x="${x + 16}" y="${y - 6}" text-anchor="middle" fill="currentColor" font-size="10.5" font-weight="700">${d.total > 0 ? d.total : ''}</text>
          <text x="${x + 16}" y="134" text-anchor="middle" fill="currentColor" opacity="0.72" font-size="11">${esc(d.label)}</text>
        </g>`;
    }).join('');

    el.innerHTML = `
      <svg viewBox="0 0 388 148" width="100%" height="156" preserveAspectRatio="xMidYMid meet" aria-label="7-day harvest trend">
        <line x1="12" y1="115" x2="376" y2="115" stroke="rgba(148,163,184,0.24)" stroke-width="1" />
        ${bars}
      </svg>`;
  }

  function renderManagerPane() {
    const allScans = opsStoreState.allScans || [];
    const scopedScans = allScans.filter((r) => matchesDateScope(r.timestamp, opsStoreState.mgrScope));
    const targets = getActiveTargets();

    const pendingTotal = allScans.filter((r) => r.status === 'Pending').length;
    const badge = document.getElementById('mgrPendingBadge');
    if (badge) badge.textContent = String(pendingTotal);

    let totalFruits = 0;
    let verifiedCount = 0;
    let verifiedFruits = 0;
    let pendingCount = 0;
    let flaggedCount = 0;
    let confSum = 0;
    let confN = 0;
    let lowConfCount = 0;

    const fruitTotals = {
      Watermelon: 0,
      'Dragon Fruit': 0,
      Kiwi: 0,
      Orange: 0
    };
    const byModel = {};

    scopedScans.forEach((r) => {
      const cnt = Number(r.total_count || 0);
      totalFruits += cnt;
      if (r.status === 'Verified') {
        verifiedCount += 1;
        verifiedFruits += cnt;
      } else if (r.status === 'Flagged') {
        flaggedCount += 1;
      } else {
        pendingCount += 1;
      }
      if (r.overall_confidence > 0) {
        confSum += Number(r.overall_confidence);
        confN += 1;
        if (r.overall_confidence * 100 < Number(targets.minConfAlertPct || 65)) {
          lowConfCount += 1;
        }
      }

      fruitTotals.Watermelon += Number(r.watermelon_count || 0);
      fruitTotals['Dragon Fruit'] += Number(r.dragon_fruit_count || 0);
      fruitTotals.Kiwi += Number(r.kiwi_count || 0);
      fruitTotals.Orange += Number(r.orange_count || 0);

      const mKey = r.model || 'resnet50';
      if (!byModel[mKey]) {
        byModel[mKey] = { runs: 0, fruits: 0, latSum: 0, latN: 0, confSum: 0, confN: 0 };
      }
      byModel[mKey].runs += 1;
      byModel[mKey].fruits += cnt;
      if (r.inference_time_ms > 0) {
        byModel[mKey].latSum += Number(r.inference_time_ms);
        byModel[mKey].latN += 1;
      }
      if (r.overall_confidence > 0) {
        byModel[mKey].confSum += Number(r.overall_confidence);
        byModel[mKey].confN += 1;
      }
    });

    const quotaFruits = ['Watermelon', 'Dragon Fruit', 'Kiwi', 'Orange'];
    const quotaTotal = quotaFruits.reduce((acc, k) => acc + Number(targets[k] || 0), 0);
    const hasQuotas = targets.configured && quotaTotal > 0;
    const targetPct = hasQuotas ? Math.min(999, Math.round((totalFruits / quotaTotal) * 100)) : null;
    const approvalRate = scopedScans.length > 0 ? Math.round((verifiedCount / scopedScans.length) * 100) : 0;
    const avgConf = confN > 0 ? (confSum / confN) * 100 : 0;

    document.getElementById('mgrKpiFruits').textContent = totalFruits;
    document.getElementById('mgrKpiScansSub').textContent = `${scopedScans.length} batch scans`;
    document.getElementById('mgrKpiTargetPct').textContent = hasQuotas ? `${targetPct}%` : 'Not Set';
    document.getElementById('mgrKpiTargetSub').textContent = hasQuotas
      ? `${totalFruits} / ${quotaTotal} quota fruits`
      : 'Set daily quotas in Targets & Alerts';
    document.getElementById('mgrKpiApprovalPct').textContent = scopedScans.length > 0 ? `${approvalRate}%` : '—';
    document.getElementById('mgrKpiVerifiedFruitsSub').textContent = `${verifiedCount} approved · ${pendingCount} pending`;
    document.getElementById('mgrKpiQualityPct').textContent = confN > 0 ? `${avgConf.toFixed(1)}%` : '—';
    document.getElementById('mgrKpiFlaggedSub').textContent = `${flaggedCount} flagged · ${lowConfCount} below ${targets.minConfAlertPct}%`;
    document.getElementById('mgrAvgConfPill').textContent = confN > 0 ? `Avg Conf: ${avgConf.toFixed(1)}%` : 'Avg Conf: —';

    // Target progress bars per fruit (real quotas when configured, otherwise live share of scanned fruits)
    const yieldWrap = document.getElementById('opsYieldBars');
    if (yieldWrap) {
      const peakFruitCount = Math.max(1, ...Object.values(fruitTotals));
      yieldWrap.innerHTML = Object.entries(fruitTotals).map(([fruit, count]) => {
        const tgt = Number(targets[fruit] || 0);
        if (hasQuotas && tgt > 0) {
          const pct = Math.min(100, Math.round((count / tgt) * 100));
          return `
            <div class="ops-yield-row">
              <div class="ops-yield-head">
                <span>${esc(fruit)}</span>
                <span>${count} / ${tgt} (${Math.round((count / tgt) * 100)}%)</span>
              </div>
              <div class="ops-yield-track">
                <div class="ops-yield-fill" style="width:${count > 0 ? Math.max(5, pct) : 0}%;background:${OPS_FRUIT_COLORS[fruit] || '#2DD4BF'};"></div>
              </div>
            </div>`;
        }
        const sharePct = totalFruits > 0 ? Math.round((count / totalFruits) * 100) : 0;
        const barW = count > 0 ? Math.max(6, Math.round((count / peakFruitCount) * 100)) : 0;
        return `
          <div class="ops-yield-row">
            <div class="ops-yield-head">
              <span>${esc(fruit)}</span>
              <span>${count} counted${totalFruits > 0 ? ` (${sharePct}% of scans)` : ''}</span>
            </div>
            <div class="ops-yield-track">
              <div class="ops-yield-fill" style="width:${barW}%;background:${OPS_FRUIT_COLORS[fruit] || '#2DD4BF'};"></div>
            </div>
          </div>`;
      }).join('');
    }

    renderCropDonut(fruitTotals, totalFruits);
    render7DayTrendChart(allScans);

    const modelWrap = document.getElementById('opsModelSummaryList');
    if (modelWrap) {
      const entries = Object.entries(byModel);
      modelWrap.innerHTML = entries.length
        ? entries.map(([mKey, m]) => {
            const avgLat = m.latN > 0 ? Math.round(m.latSum / m.latN) : 0;
            const mConf = m.confN > 0 ? `${((m.confSum / m.confN) * 100).toFixed(1)}% avg conf` : '—';
            return `
              <div class="ops-model-summary-row">
                <div>
                  <div class="ops-model-summary-name">${esc(OPS_MODEL_LABELS[mKey] || mKey)}</div>
                  <div class="ops-model-summary-meta">${m.runs} runs · ${m.fruits} fruits counted</div>
                </div>
                <div style="text-align:right">
                  <div class="ops-model-summary-name">${avgLat} ms</div>
                  <div class="ops-model-summary-meta">${mConf}</div>
                </div>
              </div>`;
          }).join('')
        : `<div class="ops-empty-msg">No scans recorded yet. Click "Sync Past Scans" or scan on Dashboard.</div>`;
    }

    // Batch Review table & QC strip
    const qcStrip = document.getElementById('mgrQcSummaryStrip');
    if (qcStrip) {
      qcStrip.innerHTML = `
        <span class="ops-status-pill pending">Pending: ${allScans.filter(r => r.status === 'Pending').length}</span>
        <span class="ops-status-pill verified">Approved: ${allScans.filter(r => r.status === 'Verified').length}</span>
        <span class="ops-status-pill flagged">Flagged: ${allScans.filter(r => r.status === 'Flagged').length}</span>`;
    }

    const q = (document.getElementById('mgrSearchInput')?.value || '').trim().toLowerCase();
    const fStatus = document.getElementById('mgrFilterStatus')?.value || '';
    const fFruit = document.getElementById('mgrFilterFruit')?.value || '';
    const fModel = document.getElementById('mgrFilterModel')?.value || '';
    const filteredAudit = allScans.filter((r) => {
      if (fStatus && r.status !== fStatus) return false;
      if (fModel && r.model !== fModel) return false;
      if (!rowHasFruit(r, fFruit)) return false;
      if (q) {
        const hay = `${r.farmer_name} ${r.farm_name} ${r.review_note} ${r.model}`.toLowerCase();
        if (!hay.includes(q)) return false;
      }
      return true;
    });

    const mgrTbody = document.getElementById('mgrScansTableBody');
    if (mgrTbody) {
      mgrTbody.innerHTML = filteredAudit.length
        ? filteredAudit.map((row) => {
            const confVal = row.overall_confidence > 0 ? Math.min(99.9, row.overall_confidence * 100) : 0;
            const confPct = confVal > 0 ? `${confVal.toFixed(1)}%` : '—';
            const opMeta = [row.farmer_name, row.farm_name].filter(Boolean).join(' · ') || 'Farm Watchman';
            const confColor = confVal === 0 ? '' : (confVal < targets.minConfAlertPct ? 'color:#FB7185;font-weight:700;' : 'color:#4ADE80;font-weight:700;');
            return `
              <tr>
                <td>${esc(fmtTime(row.timestamp))}</td>
                <td><div>${esc(opMeta)}</div>${row.review_note ? `<div class="ops-feed-sub">${esc(row.review_note)}</div>` : ''}</td>
                <td>${esc(OPS_MODEL_LABELS[row.model] || row.model)}</td>
                <td>${renderFruitPillsHtml(row)}</td>
                <td style="${confColor}">${confPct}</td>
                <td>${Math.round(row.inference_time_ms || 0)} ms</td>
                <td><span class="ops-status-pill ${row.status.toLowerCase()}">${esc(row.status)}</span></td>
                <td>
                  <div class="ops-table-actions">
                    <button type="button" class="btn btn-secondary btn-sm" data-mgr-verify="${esc(row.id)}">Approve</button>
                    <button type="button" class="btn btn-danger btn-sm" data-mgr-flag="${esc(row.id)}">Flag</button>
                  </div>
                </td>
              </tr>`;
          }).join('')
        : `<tr><td colspan="8" class="ops-empty-msg">No scan batches match the selected filters.</td></tr>`;

      mgrTbody.querySelectorAll('[data-mgr-verify]').forEach((b) => {
        b.addEventListener('click', () => handleScanReview(b.dataset.mgrVerify, 'Verified', 'Approved by Farm Manager'));
      });
      mgrTbody.querySelectorAll('[data-mgr-flag]').forEach((b) => {
        b.addEventListener('click', async () => {
          const note = typeof window.showPromptModal === 'function'
            ? await window.showPromptModal({
                title: 'Flag Batch for Recount',
                message: 'Add an inspection note or reason for flagging this fruit scan:',
                defaultValue: 'Recount needed',
                placeholder: 'Reason for flagging batch...',
                confirmText: 'Flag Batch',
                confirmTone: 'danger'
              })
            : prompt('Reason for flagging batch (e.g. Recount needed):', 'Recount needed');
          if (note !== null) handleScanReview(b.dataset.mgrFlag, 'Flagged', note);
        });
      });
    }

    // Targets form sync & Smart Alerts (show blank if not set yet so nothing looks hardcoded)
    const htRaw = opsStoreState.overview?.harvest_targets || {};
    document.getElementById('tgtWatermelon').value = targets.Watermelon > 0 ? targets.Watermelon : '';
    document.getElementById('tgtDragonFruit').value = targets['Dragon Fruit'] > 0 ? targets['Dragon Fruit'] : '';
    document.getElementById('tgtKiwi').value = targets.Kiwi > 0 ? targets.Kiwi : '';
    document.getElementById('tgtOrange').value = targets.Orange > 0 ? targets.Orange : '';
    document.getElementById('tgtMinConfAlert').value = htRaw.min_conf_alert_pct != null ? htRaw.min_conf_alert_pct : '';

    renderSmartAlertsAndNotes(allScans, fruitTotals, targets, pendingTotal, flaggedCount, lowConfCount);
  }

  function renderSmartAlertsAndNotes(allScans, fruitTotals, targets, pendingTotal, flaggedCount, lowConfCount) {
    const wrap = document.getElementById('mgrSmartAlertsList');
    const badge = document.getElementById('mgrAlertsBadge');
    const alerts = [];

    if (flaggedCount > 0) {
      alerts.push({ level: 'danger', title: `${flaggedCount} Flagged Batches`, text: 'Inspection or crate recount required in Batch Review.' });
    }
    if (lowConfCount > 0) {
      alerts.push({ level: 'warn', title: `${lowConfCount} Low-Confidence Scans`, text: `Detected batches below your ${targets.minConfAlertPct}% quality cutoff.` });
    }
    if (pendingTotal > 0) {
      alerts.push({ level: 'warn', title: `${pendingTotal} Batches Pending Approval`, text: 'Use "Approve Clean Pending" in Batch Review to sign off valid scans.' });
    }
    Object.entries(fruitTotals).forEach(([fruit, cnt]) => {
      const tgt = Number(targets[fruit] || 0);
      if (targets.configured && tgt > 0 && cnt >= tgt) {
        alerts.push({ level: 'success', title: `${fruit} Target Reached`, text: `${cnt} counted vs ${tgt} target quota (${Math.round((cnt / tgt) * 100)}%).` });
      }
    });
    if (!targets.configured && allScans.length > 0) {
      alerts.push({ level: 'info', title: 'No Harvest Targets Set Yet', text: 'Enter daily crop targets on the left to track quota progress.' });
    }
    if (!allScans.length) {
      alerts.push({ level: 'info', title: 'No Harvest Scans Recorded Yet', text: 'Run scans in Farm Watchman Dashboard or click "Sync Past Scans" in Harvest Overview.' });
    }

    if (badge) badge.textContent = String(flaggedCount + pendingTotal);
    if (!wrap) return;

    const alertsHtml = alerts.map((a) => `
      <div class="mgr-alert-card ${a.level}">
        <div>
          <div class="ops-feed-title">${esc(a.title)}</div>
          <div class="ops-feed-sub">${esc(a.text)}</div>
        </div>
      </div>`).join('');

    const notesHtml = (opsStoreState.watchNotes || []).map((n) => `
      <div class="ops-feed-item">
        <div class="ops-feed-head">
          <div>
            <div class="ops-feed-title">${esc(n.summary)}</div>
            <div class="ops-feed-sub">${esc(n.guard_name)} · ${esc(fmtTime(n.timestamp))}</div>
          </div>
          <button type="button" class="btn btn-danger btn-sm" data-note-del="${esc(n.id)}">Remove</button>
        </div>
      </div>`).join('');

    wrap.innerHTML = alertsHtml + notesHtml;
    wrap.querySelectorAll('[data-note-del]').forEach((btn) => {
      btn.addEventListener('click', async () => {
        await apiJson(`/api/ops/watch-logs/${encodeURIComponent(btn.dataset.noteDel)}`, { method: 'DELETE' });
        await refreshAllRoleData();
      });
    });
  }

  function printManagerReport() {
    const scans = opsStoreState.allScans.filter((r) => matchesDateScope(r.timestamp, opsStoreState.mgrScope));
    const totals = { Watermelon: 0, 'Dragon Fruit': 0, Kiwi: 0, Orange: 0 };
    let total = 0;
    let verified = 0;
    scans.forEach((r) => {
      total += Number(r.total_count || 0);
      if (r.status === 'Verified') verified += 1;
      totals.Watermelon += Number(r.watermelon_count || 0);
      totals['Dragon Fruit'] += Number(r.dragon_fruit_count || 0);
      totals.Kiwi += Number(r.kiwi_count || 0);
      totals.Orange += Number(r.orange_count || 0);
    });
    const w = window.open('', '_blank', 'width=840,height=640');
    if (!w) return;
    w.document.write(`<!DOCTYPE html><html><head><title>FruitScan Farm Manager Harvest Report</title>
      <style>body{font-family:system-ui,sans-serif;padding:24px;color:#111}h1{margin:0 0 6px}table{width:100%;border-collapse:collapse;margin-top:16px}th,td{border:1px solid #cbd5e1;padding:8px 10px;text-align:left;font-size:13px}th{background:#f1f5f9}</style>
      </head><body>
      <h1>FruitScan Harvest Summary (${esc(opsStoreState.mgrScope.toUpperCase())})</h1>
      <p>Generated: ${esc(new Date().toLocaleString())} · Scans: ${scans.length} · Approved: ${verified} · Total Fruits: ${total}</p>
      <table><tr><th>Watermelon</th><th>Dragon Fruit</th><th>Kiwi</th><th>Orange</th></tr>
      <tr><td>${totals.Watermelon}</td><td>${totals['Dragon Fruit']}</td><td>${totals.Kiwi}</td><td>${totals.Orange}</td></tr></table>
      <table><tr><th>Time</th><th>Watchman</th><th>Model</th><th>Total Fruits</th><th>Status</th></tr>
      ${scans.slice(0, 60).map(r => `<tr><td>${esc(fmtTime(r.timestamp))}</td><td>${esc(r.farmer_name)}</td><td>${esc(OPS_MODEL_LABELS[r.model] || r.model)}</td><td>${r.total_count}</td><td>${esc(r.status)}</td></tr>`).join('')}
      </table></body></html>`);
    w.document.close();
    w.print();
  }

  /* ==========================================================================
     ADMIN RENDERER & DIAGNOSTICS
     ========================================================================== */
  function computeCalibratedPct(temp, bias, rawP) {
    const p = Math.min(0.9999, Math.max(0.0001, Number(rawP)));
    const t = Math.max(0.1, Number(temp) || 1.0);
    const b = Number(bias) || 0.0;
    const z = (Math.log(p / (1 - p)) / t) + b;
    const cal = Math.min(0.999, Math.max(0, 1 / (1 + Math.exp(-z))));
    return `${(cal * 100).toFixed(1)}%`;
  }

  function updateAdminCalibPreview() {
    const box = document.getElementById('admCalibPreview');
    if (!box) return;
    const avgByModel = {};
    (opsStoreState.allScans || []).forEach((s) => {
      if (!(s.overall_confidence > 0)) return;
      if (!avgByModel[s.model]) avgByModel[s.model] = { sum: 0, n: 0 };
      avgByModel[s.model].sum += Number(s.overall_confidence);
      avgByModel[s.model].n += 1;
    });
    const specs = [
      { key: 'mobilenet_v3', label: 'MobileNetV3', tId: 'cfgTempMobileNet', bId: 'cfgBiasMobileNet', defT: 3.0, defB: -0.35 },
      { key: 'efficientnet_b0', label: 'EfficientNet-B0', tId: 'cfgTempEfficientNet', bId: 'cfgBiasEfficientNet', defT: 2.8, defB: -0.15 },
      { key: 'resnet50', label: 'ResNet50', tId: 'cfgTempResNet', bId: 'cfgBiasResNet', defT: 2.6, defB: 0.05 }
    ];
    box.innerHTML = `
      <div class="ops-calib-title">Live Score Effect on Recent Watchman Scans</div>
      ${specs.map((sp) => {
        const t = parseFloat(document.getElementById(sp.tId)?.value ?? sp.defT);
        const b = parseFloat(document.getElementById(sp.bId)?.value ?? sp.defB);
        const st = avgByModel[sp.key];
        const detail = st && st.n > 0
          ? `Avg scan ${((st.sum / st.n) * 100).toFixed(1)}% across ${st.n} runs -> <strong>${computeCalibratedPct(t, b, st.sum / st.n)}</strong> tuned`
          : 'No Watchman scans recorded yet for this detector';
        return `
          <div class="ops-calib-meta" style="display:flex;justify-content:space-between;gap:10px;padding:3px 0;">
            <strong>${esc(sp.label)}</strong>
            <span>${detail}</span>
          </div>`;
      }).join('')}`;
  }

  function applyAdminPreset(presetName) {
    const presets = {
      balanced: {
        thresh: '0.50', speed: 'balanced', autoFlag: 55,
        cal: { mn: [3.0, -0.35], en: [2.8, -0.15], rn: [2.6, 0.05] },
        label: 'Balanced (Recommended)'
      },
      strict: {
        thresh: '0.75', speed: 'high_detail', autoFlag: 75,
        cal: { mn: [2.4, -0.50], en: [2.2, -0.25], rn: [2.0, -0.05] },
        label: 'Strict Accuracy'
      },
      fast: {
        thresh: '0.25', speed: 'fast', autoFlag: 45,
        cal: { mn: [3.2, -0.25], en: [3.0, -0.10], rn: [2.8, 0.05] },
        label: 'Fast Scanning'
      }
    };
    const p = presets[presetName];
    if (!p) return;
    document.getElementById('cfgMaintenanceMode').checked = false;
    document.getElementById('cfgDefaultThresh').value = p.thresh;
    document.getElementById('cfgDefaultSpeed').value = p.speed;
    document.getElementById('cfgAutoFlagConf').value = p.autoFlag;
    document.getElementById('cfgEnableMobileNet').checked = true;
    document.getElementById('cfgEnableEfficientNet').checked = true;
    document.getElementById('cfgEnableResNet').checked = true;
    document.getElementById('cfgTempMobileNet').value = p.cal.mn[0];
    document.getElementById('cfgBiasMobileNet').value = p.cal.mn[1];
    document.getElementById('cfgTempEfficientNet').value = p.cal.en[0];
    document.getElementById('cfgBiasEfficientNet').value = p.cal.en[1];
    document.getElementById('cfgTempResNet').value = p.cal.rn[0];
    document.getElementById('cfgBiasResNet').value = p.cal.rn[1];
    updateAdminCalibPreview();
    showToast(`${p.label} preset loaded — click Save System Rules to apply`, 'info');
  }

  function renderAdminPane() {
    const ov = opsStoreState.overview;
    const cfg = ov?.system_config;
    const ms = opsStoreState.modelsStatus;
    const health = opsStoreState.health;

    if (ov && cfg) {
      const enabledCount = Object.values(cfg.enabled_models || {}).filter(Boolean).length;
      const runtimeLabel = health
        ? (health.runtime?.includes('ONNX') ? 'ONNX' : (health.runtime || 'PyTorch'))
        : 'Offline';
      document.getElementById('admKpiRuntime').textContent = runtimeLabel;
      document.getElementById('admKpiDeviceSub').textContent = health
        ? `Running on ${(health.device || 'cpu').toUpperCase()}`
        : 'Backend connection unavailable';
      document.getElementById('admKpiModelsCount').textContent = `${ms?.total_available ?? 0} / ${ms?.total_expected ?? 9}`;
      document.getElementById('admKpiEnabledSub').textContent = `${enabledCount} of 3 detectors enabled`;
      document.getElementById('admKpiDbSize').textContent = `${ov.db_size_kb ?? 0} KB`;
      document.getElementById('admKpiTotalRowsSub').textContent = `${ov.scans.total} scans · ${ov.staff.total} members`;
      document.getElementById('admKpiMaintState').textContent = cfg.maintenance_mode ? 'Paused' : 'Active';
      document.getElementById('admKpiConfigUpdatedSub').textContent = cfg.updated_at ? `Updated ${fmtTime(cfg.updated_at)}` : 'Default rules';

      const statusPill = document.getElementById('admStatusModePill');
      if (statusPill) {
        if (!health) {
          statusPill.textContent = 'Backend Offline';
          statusPill.className = 'ops-status-pill flagged';
        } else {
          statusPill.textContent = cfg.maintenance_mode ? 'Scanning Paused' : 'System Online';
          statusPill.className = `ops-status-pill ${cfg.maintenance_mode ? 'flagged' : 'active'}`;
        }
      }
      const headerNote = document.getElementById('admHeaderPathNote');
      if (headerNote) {
        headerNote.textContent = `${health ? 'AI Engine Ready' : 'Engine Offline'} · ${ov.scans.total} scan records saved · ${ov.db_size_kb ?? 0} KB storage`;
      }

      const speedLabels = { fast: 'Fast', balanced: 'Balanced', high_detail: 'High Detail' };
      const policyList = document.getElementById('admOverviewPolicyList');
      if (policyList) {
        policyList.innerHTML = `
          <div class="ops-calib-card">
            <div class="ops-calib-title">Watchman Scan Rules</div>
            <div class="ops-calib-meta">Min Match: <strong>${Math.round(cfg.default_threshold * 100)}%</strong> · Speed: <strong>${esc(speedLabels[cfg.default_speed_mode] || cfg.default_speed_mode)}</strong> · Auto-Flag Below: <strong>${Math.round(cfg.auto_flag_below_conf * 100)}%</strong></div>
          </div>
          <div class="ops-calib-card">
            <div class="ops-calib-title">Enabled AI Detectors</div>
            <div class="ops-calib-meta">MobileNetV3: <strong>${cfg.enabled_models?.mobilenet_v3 !== false ? 'On' : 'Off'}</strong> · EfficientNet-B0: <strong>${cfg.enabled_models?.efficientnet_b0 !== false ? 'On' : 'Off'}</strong> · ResNet50: <strong>${cfg.enabled_models?.resnet50 !== false ? 'On' : 'Off'}</strong></div>
          </div>
          <div class="ops-calib-card">
            <div class="ops-calib-title">Team Announcement Banner</div>
            <div class="ops-calib-meta">${cfg.system_notice ? esc(cfg.system_notice) : 'No announcement active'}</div>
          </div>`;
      }

      const archBars = document.getElementById('admArchUsageBars');
      if (archBars) {
        const archMeta = [
          { key: 'mobilenet_v3', label: 'MobileNetV3 Large', color: '#38BDF8' },
          { key: 'efficientnet_b0', label: 'EfficientNet-B0', color: '#2DD4BF' },
          { key: 'resnet50', label: 'ResNet50', color: '#A855F7' }
        ];
        const counts = { mobilenet_v3: { runs: 0, fruits: 0, latSum: 0, latN: 0 }, efficientnet_b0: { runs: 0, fruits: 0, latSum: 0, latN: 0 }, resnet50: { runs: 0, fruits: 0, latSum: 0, latN: 0 } };
        (opsStoreState.allScans || []).forEach((s) => {
          const bucket = counts[s.model];
          if (!bucket) return;
          bucket.runs += 1;
          bucket.fruits += Number(s.total_count || 0);
          if (s.inference_time_ms > 0) {
            bucket.latSum += Number(s.inference_time_ms);
            bucket.latN += 1;
          }
        });
        const maxRuns = Math.max(1, ...archMeta.map((a) => counts[a.key].runs));
        archBars.innerHTML = archMeta.map((a) => {
          const st = counts[a.key];
          const isEnabled = cfg.enabled_models?.[a.key] !== false;
          const avgLat = st.latN > 0 ? `${Math.round(st.latSum / st.latN)} ms avg` : 'no latency data';
          const barPct = st.runs > 0 ? Math.max(8, Math.round((st.runs / maxRuns) * 100)) : 0;
          return `
            <div class="ops-yield-row">
              <div class="ops-yield-head">
                <span style="display:inline-flex;align-items:center;gap:8px;">
                  <span>${esc(a.label)}</span>
                  <span class="ops-status-pill ${isEnabled ? 'active' : 'off-duty'}">${isEnabled ? 'Enabled' : 'Disabled'}</span>
                </span>
                <span>${st.runs} runs · ${st.fruits} fruits · ${avgLat}</span>
              </div>
              <div class="ops-yield-track">
                <div class="ops-yield-fill" style="width:${barPct}%;background:${a.color};opacity:${isEnabled ? '1' : '0.4'};"></div>
              </div>
            </div>`;
        }).join('');
      }

      document.getElementById('cfgMaintenanceMode').checked = Boolean(cfg.maintenance_mode);
      document.getElementById('cfgSystemNotice').value = cfg.system_notice || '';
      document.getElementById('cfgDefaultThresh').value = Number(cfg.default_threshold || 0.5).toFixed(2);
      document.getElementById('cfgDefaultSpeed').value = cfg.default_speed_mode || 'balanced';
      document.getElementById('cfgAutoFlagConf').value = Math.round((cfg.auto_flag_below_conf ?? 0.55) * 100);

      document.getElementById('cfgEnableMobileNet').checked = cfg.enabled_models?.mobilenet_v3 !== false;
      document.getElementById('cfgEnableEfficientNet').checked = cfg.enabled_models?.efficientnet_b0 !== false;
      document.getElementById('cfgEnableResNet').checked = cfg.enabled_models?.resnet50 !== false;

      document.getElementById('cfgTempMobileNet').value = cfg.calibration?.mobilenet_v3?.temperature ?? 3.0;
      document.getElementById('cfgBiasMobileNet').value = cfg.calibration?.mobilenet_v3?.bias ?? -0.35;
      document.getElementById('cfgTempEfficientNet').value = cfg.calibration?.efficientnet_b0?.temperature ?? 2.8;
      document.getElementById('cfgBiasEfficientNet').value = cfg.calibration?.efficientnet_b0?.bias ?? -0.15;
      document.getElementById('cfgTempResNet').value = cfg.calibration?.resnet50?.temperature ?? 2.6;
      document.getElementById('cfgBiasResNet').value = cfg.calibration?.resnet50?.bias ?? 0.05;

      document.getElementById('cfgLastUpdatedLabel').textContent = cfg.updated_at
        ? `Saved by ${cfg.updated_by || 'Admin'} at ${fmtTime(cfg.updated_at)}`
        : 'Using default rules';

      updateAdminCalibPreview();
    }

    const allStaff = opsStoreState.staff || [];
    const roleStrip = document.getElementById('admRoleSummaryStrip');
    if (roleStrip) {
      const watchCount = allStaff.filter((m) => m.role === 'Watchman' || m.role === 'Farmer').length;
      const mgrCount = allStaff.filter((m) => m.role === 'Farm Manager').length;
      const admCount = allStaff.filter((m) => m.role === 'Admin').length;
      roleStrip.innerHTML = `
        <span class="ops-status-pill active">Total: ${allStaff.length}</span>
        <span class="ops-status-pill standby">Watchmen: ${watchCount}</span>
        <span class="ops-status-pill harvesting">Managers: ${mgrCount}</span>
        <span class="ops-status-pill pending">Admins: ${admCount}</span>`;
    }
    const roleFilter = document.getElementById('admRoleFilter')?.value || 'all';
    const visibleStaff = roleFilter === 'all'
      ? allStaff
      : allStaff.filter((m) => (m.role || '') === roleFilter);
    renderStaffList('admStaffList', visibleStaff);

    const sub = document.getElementById('opsModelsRuntimeSub');
    if (ms && sub) {
      sub.textContent = `${ms.runtime || 'ONNX'} · ${ms.total_available}/${ms.total_expected} model files ready in ${ms.model_dir}`;
    }
    const sizePill = document.getElementById('admTotalModelsSizePill');
    if (sizePill && ms?.models) {
      const totalMb = ms.models.reduce((acc, m) => acc + Number(m.size_mb || 0), 0);
      sizePill.textContent = `${totalMb.toFixed(1)} MB total`;
    }
    const mBody = document.getElementById('opsModelsTableBody');
    if (mBody && ms?.models) {
      mBody.innerHTML = ms.models.map((m) => `
        <tr>
          <td>${esc(m.name)}</td>
          <td>${esc(m.architecture)}</td>
          <td>${esc(m.fruit)}</td>
          <td>${esc(m.runtime)}</td>
          <td>${m.size_mb ?? '—'} MB</td>
          <td><span class="ops-status-pill ${m.exists ? 'active' : 'flagged'}">${m.exists ? 'Ready' : 'Missing'}</span></td>
        </tr>`).join('');
    }

    const admQ = (document.getElementById('admScanSearchInput')?.value || '').trim().toLowerCase();
    const admStFilter = document.getElementById('admScanStatusFilter')?.value || 'all';
    const filteredAdmScans = (opsStoreState.allScans || []).filter((row) => {
      if (admStFilter !== 'all' && row.status !== admStFilter) return false;
      if (!admQ) return true;
      const hay = [
        row.farmer_name,
        row.farm_name,
        OPS_MODEL_LABELS[row.model] || row.model,
        row.status,
        row.review_note,
        row.watermelon_count > 0 ? 'watermelon' : '',
        row.dragon_fruit_count > 0 ? 'dragon fruit' : '',
        row.kiwi_count > 0 ? 'kiwi' : '',
        row.orange_count > 0 ? 'orange' : ''
      ].join(' ').toLowerCase();
      return hay.includes(admQ);
    });

    const admTbody = document.getElementById('admScansTableBody');
    if (admTbody) {
      admTbody.innerHTML = filteredAdmScans.length
        ? filteredAdmScans.map((row) => {
            const confPct = row.overall_confidence > 0 ? `${Math.min(99.9, row.overall_confidence * 100).toFixed(1)}%` : '—';
            const opMeta = [row.farmer_name, row.farm_name].filter(Boolean).join(' · ') || 'Farm Watchman';
            return `
              <tr>
                <td>${esc(fmtTime(row.timestamp))}</td>
                <td>${esc(opMeta)}</td>
                <td>${esc(OPS_MODEL_LABELS[row.model] || row.model)}</td>
                <td>${renderFruitPillsHtml(row)}</td>
                <td>${confPct}</td>
                <td>${Math.round(row.inference_time_ms || 0)} ms</td>
                <td><span class="ops-status-pill ${row.status.toLowerCase()}">${esc(row.status)}</span></td>
                <td>
                  <div class="ops-table-actions">
                    <button type="button" class="btn btn-secondary btn-sm" data-adm-verify="${esc(row.id)}">Approve</button>
                    <button type="button" class="btn btn-danger btn-sm" data-adm-del="${esc(row.id)}">Delete</button>
                  </div>
                </td>
              </tr>`;
          }).join('')
        : `<tr><td colspan="8" class="ops-empty-msg">No scan logs match your filter.</td></tr>`;

      admTbody.querySelectorAll('[data-adm-verify]').forEach((b) => {
        b.addEventListener('click', () => handleScanReview(b.dataset.admVerify, 'Verified', 'Admin approved'));
      });
      admTbody.querySelectorAll('[data-adm-del]').forEach((b) => {
        b.addEventListener('click', () => handleScanDelete(b.dataset.admDel));
      });
    }
  }

  function renderStaffList(containerId, list) {
    const wrap = document.getElementById(containerId);
    if (!wrap) return;
    if (!list.length) {
      wrap.innerHTML = `<div class="ops-empty-msg">No team members match the current filter.</div>`;
      return;
    }

    const statusDisplayMap = {
      'On Duty': 'Active',
      Standby: 'Standby',
      'Off Duty': 'Inactive'
    };

    const allScans = opsStoreState.allScans || [];
    const allNotes = opsStoreState.watchNotes || [];
    wrap.innerHTML = list.map((m) => {
      const cls = m.status.toLowerCase().replace(/\s+/g, '-');
      const statusLabel = statusDisplayMap[m.status] || m.status;
      const needle = (m.full_name || '').trim().toLowerCase();
      const scanCnt = needle ? allScans.filter((s) => (s.farmer_name || '').trim().toLowerCase() === needle).length : 0;
      const revCnt = needle ? allScans.filter((s) => (s.reviewed_by || '').trim().toLowerCase() === needle).length : 0;
      const noteCnt = needle ? allNotes.filter((n) => (n.guard_name || '').trim().toLowerCase() === needle).length : 0;
      const actParts = [];
      if (scanCnt > 0) actParts.push(`${scanCnt} scans`);
      if (revCnt > 0) actParts.push(`${revCnt} reviews`);
      if (noteCnt > 0) actParts.push(`${noteCnt} notes`);
      const actText = actParts.length ? ` · ${actParts.join(' · ')}` : '';
      return `
        <div class="ops-feed-item">
          <div class="ops-feed-head">
            <div>
              <div class="ops-feed-title">${esc(m.full_name)} · ${esc(m.role)}</div>
              <div class="ops-feed-sub">${esc(m.assigned_area || 'General Farm')}${esc(actText)}</div>
            </div>
            <span class="ops-status-pill ${cls}">${esc(statusLabel)}</span>
          </div>
          <div class="ops-feed-actions">
            <select class="ops-input ops-select-compact ops-input-sm" data-stf-role="${esc(m.id)}">
              ${[
                { value: 'Watchman', label: 'Farm Watchman' },
                { value: 'Farm Manager', label: 'Farm Manager' },
                { value: 'Admin', label: 'Admin' }
              ].map((r) => `<option value="${r.value}" ${m.role === r.value || (m.role === 'Farmer' && r.value === 'Watchman') ? 'selected' : ''}>${r.label}</option>`).join('')}
            </select>
            <select class="ops-input ops-select-compact ops-input-sm" data-stf-status="${esc(m.id)}">
              ${['On Duty', 'Standby', 'Off Duty'].map((st) => `<option value="${st}" ${m.status === st ? 'selected' : ''}>${statusDisplayMap[st]}</option>`).join('')}
            </select>
            <button type="button" class="btn btn-danger btn-sm" data-stf-del="${esc(m.id)}">Remove</button>
          </div>
        </div>`;
    }).join('');

    wrap.querySelectorAll('[data-stf-role]').forEach((sel) => {
      sel.addEventListener('change', async () => {
        await apiJson(`/api/ops/staff/${encodeURIComponent(sel.dataset.stfRole)}`, {
          method: 'PATCH',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ role: sel.value })
        });
        showToast(`Role updated to ${sel.value}`, 'success');
        await refreshAllRoleData();
      });
    });

    wrap.querySelectorAll('[data-stf-status]').forEach((sel) => {
      sel.addEventListener('change', async () => {
        await apiJson(`/api/ops/staff/${encodeURIComponent(sel.dataset.stfStatus)}`, {
          method: 'PATCH',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ status: sel.value })
        });
        showToast(`Duty status set to ${sel.value}`, 'success');
        await refreshAllRoleData();
      });
    });

    wrap.querySelectorAll('[data-stf-del]').forEach((btn) => {
      btn.addEventListener('click', async () => {
        await apiJson(`/api/ops/staff/${encodeURIComponent(btn.dataset.stfDel)}`, { method: 'DELETE' });
        await refreshAllRoleData();
      });
    });
  }

  async function handleScanReview(scanId, status, reviewNote) {
    try {
      await apiJson(`/api/ops/scans/${encodeURIComponent(scanId)}`, {
        method: 'PATCH',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ status, review_note: reviewNote, reviewed_by: getActorName() })
      });
      showToast(`Batch marked ${status}`, 'success');
      await refreshAllRoleData();
    } catch (err) {
      showToast(`Update failed: ${err.message}`, 'error');
    }
  }

  async function handleScanDelete(scanId) {
    const ok = typeof window.showConfirmModal === 'function'
      ? await window.showConfirmModal({
          title: 'Delete Scan Record',
          message: 'Remove this scan audit record permanently from the database?',
          confirmText: 'Delete Record',
          confirmTone: 'danger'
        })
      : confirm('Delete this scan record from database?');
    if (!ok) return;
    try {
      await apiJson(`/api/ops/scans/${encodeURIComponent(scanId)}`, { method: 'DELETE' });
      showToast('Scan deleted', 'info');
      await refreshAllRoleData();
    } catch (err) {
      showToast(`Delete failed: ${err.message}`, 'error');
    }
  }

  function exportOpsCsv() {
    const rows = opsStoreState.allScans || [];
    if (!rows.length) {
      showToast('No scans available to export', 'info');
      return;
    }
    const headers = [
      'id', 'timestamp', 'farmer_name', 'farm_name', 'model',
      'speed_mode', 'total_count', 'watermelon_count', 'dragon_fruit_count',
      'kiwi_count', 'orange_count', 'overall_confidence', 'inference_time_ms',
      'status', 'review_note', 'reviewed_by'
    ];
    const cell = (v) => {
      const s = String(v ?? '').replace(/\r?\n/g, ' ');
      return /[",]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
    };
    const csv = [headers.join(','), ...rows.map((r) => headers.map((h) => cell(r[h])).join(','))].join('\n');
    const blob = new Blob([csv], { type: 'text/csv;charset=utf-8;' });
    triggerFileDownload(blob, `fruitscan_harvest_report_${new Date().toISOString().slice(0, 10)}.csv`);
  }

  function exportOpsSnapshot() {
    const blob = new Blob([JSON.stringify({
      exported_at: new Date().toISOString(),
      targets: getActiveTargets(),
      overview: opsStoreState.overview,
      scans: opsStoreState.allScans,
      staff: opsStoreState.staff
    }, null, 2)], { type: 'application/json' });
    triggerFileDownload(blob, `fruitscan_snapshot_${new Date().toISOString().slice(0, 10)}.json`);
  }

  document.addEventListener('DOMContentLoaded', () => {
    document.querySelectorAll('[data-tab-jump]').forEach((btn) => {
      btn.addEventListener('click', () => {
        if (typeof switchTab === 'function') switchTab(btn.dataset.tabJump);
      });
    });

    document.querySelectorAll('#mgrDateScopeGroup .seg-btn').forEach((btn) => {
      btn.addEventListener('click', () => {
        opsStoreState.mgrScope = btn.dataset.scope || 'all';
        document.querySelectorAll('#mgrDateScopeGroup .seg-btn').forEach((b) => {
          b.classList.toggle('active', b === btn);
        });
        renderManagerPane();
      });
    });

    document.getElementById('btnMgrSyncHistory')?.addEventListener('click', async () => {
      await syncLocalHistoryToBackend(false);
      await refreshAllRoleData();
    });
    document.getElementById('btnMgrPrintReport')?.addEventListener('click', printManagerReport);
    document.getElementById('btnAdmRefresh')?.addEventListener('click', () => refreshAllRoleData());
    document.getElementById('btnMgrRefresh')?.addEventListener('click', () => refreshAllRoleData());
    document.getElementById('btnMgrOverviewRefresh')?.addEventListener('click', () => refreshAllRoleData());
    document.getElementById('mgrSearchInput')?.addEventListener('input', renderManagerPane);
    document.getElementById('mgrFilterStatus')?.addEventListener('change', renderManagerPane);
    document.getElementById('mgrFilterFruit')?.addEventListener('change', renderManagerPane);
    document.getElementById('mgrFilterModel')?.addEventListener('change', renderManagerPane);
    document.getElementById('btnMgrExportCsv')?.addEventListener('click', exportOpsCsv);
    document.getElementById('btnMgrExportJson')?.addEventListener('click', exportOpsSnapshot);
    document.getElementById('btnAdmExportCsv')?.addEventListener('click', exportOpsCsv);
    document.getElementById('btnAdminExportSnapshot')?.addEventListener('click', exportOpsSnapshot);
    document.getElementById('btnOpsVerifyModels')?.addEventListener('click', () => refreshAllRoleData());

    document.getElementById('btnMgrBulkVerify')?.addEventListener('click', async () => {
      const targets = getActiveTargets();
      const cutoff = Math.max(0, Math.min(0.95, Number(targets.minConfAlertPct || 0) / 100.0));
      try {
        const res = await apiJson('/api/ops/scans/bulk-verify', {
          method: 'PATCH',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ min_confidence: cutoff, reviewed_by: getActorName() })
        });
        showToast(`Approved ${res.verified_count || 0} clean pending batches (>= ${targets.minConfAlertPct}% conf)`, 'success');
        await refreshAllRoleData();
      } catch (err) {
        showToast(`Bulk approve failed: ${err.message}`, 'error');
      }
    });

    document.getElementById('mgrTargetsForm')?.addEventListener('submit', async (e) => {
      e.preventDefault();
      const rawCutoff = document.getElementById('tgtMinConfAlert').value.trim();
      const payload = {
        Watermelon: Math.max(0, parseInt(document.getElementById('tgtWatermelon').value || '0', 10)),
        'Dragon Fruit': Math.max(0, parseInt(document.getElementById('tgtDragonFruit').value || '0', 10)),
        Kiwi: Math.max(0, parseInt(document.getElementById('tgtKiwi').value || '0', 10)),
        Orange: Math.max(0, parseInt(document.getElementById('tgtOrange').value || '0', 10)),
        min_conf_alert_pct: rawCutoff ? Math.max(10, Math.min(95, parseInt(rawCutoff, 10))) : null,
        updated_by: getActorName()
      };
      try {
        await apiJson('/api/ops/targets', {
          method: 'PATCH',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify(payload)
        });
        showToast('Harvest targets & quality policy saved', 'success');
        await refreshAllRoleData();
      } catch (err) {
        showToast(`Save targets failed: ${err.message}`, 'error');
      }
    });

    document.getElementById('mgrNoteForm')?.addEventListener('submit', async (e) => {
      e.preventDefault();
      const txt = document.getElementById('mgrNoteInput')?.value.trim();
      if (!txt) return;
      try {
        await apiJson('/api/ops/watch-logs', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            guard_name: getActorName(),
            sector_name: 'Harvest Operations',
            event_type: 'Harvest Dispatch',
            severity: 'Normal',
            summary: txt
          })
        });
        document.getElementById('mgrNoteInput').value = '';
        showToast('Harvest note saved', 'success');
        await refreshAllRoleData();
      } catch (err) {
        showToast(`Note error: ${err.message}`, 'error');
      }
    });

    document.querySelectorAll('[data-adm-preset]').forEach((btn) => {
      btn.addEventListener('click', () => applyAdminPreset(btn.dataset.admPreset));
    });

    [
      'cfgTempMobileNet', 'cfgBiasMobileNet',
      'cfgTempEfficientNet', 'cfgBiasEfficientNet',
      'cfgTempResNet', 'cfgBiasResNet'
    ].forEach((id) => {
      document.getElementById(id)?.addEventListener('input', updateAdminCalibPreview);
    });

    document.getElementById('admRoleFilter')?.addEventListener('change', renderAdminPane);
    document.getElementById('admScanSearchInput')?.addEventListener('input', renderAdminPane);
    document.getElementById('admScanStatusFilter')?.addEventListener('change', renderAdminPane);

    document.getElementById('btnAdmSyncHistory')?.addEventListener('click', async () => {
      await syncLocalHistoryToBackend(false);
      await refreshAllRoleData();
    });

    document.getElementById('btnAdminTestHealth')?.addEventListener('click', async () => {
      const t0 = performance.now();
      try {
        const res = await fetch(`${getBackendBase()}/api/health`);
        if (!res.ok) throw new Error(`HTTP ${res.status}`);
        const health = await res.json();
        const dt = Math.round(performance.now() - t0);
        opsStoreState.health = health;
        renderAdminPane();
        showToast(`Connected cleanly (${health.runtime || 'ONNX'} · ${(health.device || 'cpu').toUpperCase()}) in ${dt} ms`, 'success');
      } catch (err) {
        showToast(`Connection check failed: ${err.message}`, 'error');
      }
    });

    document.getElementById('admStaffForm')?.addEventListener('submit', async (e) => {
      e.preventDefault();
      try {
        await apiJson('/api/ops/staff', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            full_name: document.getElementById('admStfName').value.trim(),
            role: document.getElementById('admStfRole').value,
            assigned_area: document.getElementById('admStfArea').value.trim(),
            shift: 'Standard',
            status: document.getElementById('admStfStatus')?.value || 'On Duty'
          })
        });
        document.getElementById('admStfName').value = '';
        document.getElementById('admStfArea').value = '';
        showToast('Team member added', 'success');
        await refreshAllRoleData();
      } catch (err) {
        showToast(`Could not add member: ${err.message}`, 'error');
      }
    });

    document.getElementById('adminSystemConfigForm')?.addEventListener('submit', async (e) => {
      e.preventDefault();
      const autoFlagPct = parseFloat(document.getElementById('cfgAutoFlagConf').value || '55');
      const payload = {
        updated_by: getActorName(),
        maintenance_mode: Boolean(document.getElementById('cfgMaintenanceMode').checked),
        system_notice: document.getElementById('cfgSystemNotice').value.trim(),
        default_threshold: parseFloat(document.getElementById('cfgDefaultThresh').value || '0.50'),
        default_speed_mode: document.getElementById('cfgDefaultSpeed').value || 'balanced',
        auto_flag_below_conf: Math.max(0, Math.min(0.95, autoFlagPct / 100.0)),
        enabled_models: {
          mobilenet_v3: Boolean(document.getElementById('cfgEnableMobileNet').checked),
          efficientnet_b0: Boolean(document.getElementById('cfgEnableEfficientNet').checked),
          resnet50: Boolean(document.getElementById('cfgEnableResNet').checked)
        },
        calibration: {
          mobilenet_v3: {
            temperature: parseFloat(document.getElementById('cfgTempMobileNet').value || '3.0'),
            bias: parseFloat(document.getElementById('cfgBiasMobileNet').value || '-0.35')
          },
          efficientnet_b0: {
            temperature: parseFloat(document.getElementById('cfgTempEfficientNet').value || '2.8'),
            bias: parseFloat(document.getElementById('cfgBiasEfficientNet').value || '-0.15')
          },
          resnet50: {
            temperature: parseFloat(document.getElementById('cfgTempResNet').value || '2.6'),
            bias: parseFloat(document.getElementById('cfgBiasResNet').value || '0.05')
          }
        }
      };
      try {
        await apiJson('/api/admin/config', {
          method: 'PATCH',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify(payload)
        });
        showToast('System configuration updated live!', 'success');
        await refreshAllRoleData();
        if (typeof fetchPublicSystemConfig === 'function') fetchPublicSystemConfig();
      } catch (err) {
        showToast(`Config update failed: ${err.message}`, 'error');
      }
    });

    document.getElementById('btnResetSystemConfig')?.addEventListener('click', async () => {
      const ok = typeof window.showConfirmModal === 'function'
        ? await window.showConfirmModal({
            title: 'Reset System Defaults',
            message: 'Reset system policy, enabled models, and confidence calibration back to default settings?',
            confirmText: 'Reset Defaults',
            confirmTone: 'danger'
          })
        : confirm('Reset system policy, enabled models, and calibration to defaults?');
      if (!ok) return;
      try {
        await apiJson('/api/admin/config/reset', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ updated_by: getActorName() })
        });
        showToast('System config reset to defaults', 'info');
        await refreshAllRoleData();
        if (typeof fetchPublicSystemConfig === 'function') fetchPublicSystemConfig();
      } catch (err) {
        showToast(`Reset failed: ${err.message}`, 'error');
      }
    });

    document.getElementById('btnAdminReloadEngine')?.addEventListener('click', async () => {
      try {
        const res = await apiJson('/api/admin/reload-engine', { method: 'POST' });
        showToast(`Engine reloaded (${res.cleared_sessions} cleared, ${res.total_available}/${res.total_expected} ready)`, 'success');
        await refreshAllRoleData();
      } catch (err) {
        showToast(`Reload failed: ${err.message}`, 'error');
      }
    });

    document.getElementById('btnOpsClearScans')?.addEventListener('click', async () => {
      const ok = typeof window.showConfirmModal === 'function'
        ? await window.showConfirmModal({
            title: 'Purge All Scan Logs',
            message: 'Permanently delete ALL recorded scan audit rows from the database? This cannot be undone.',
            confirmText: 'Purge Database',
            confirmTone: 'danger'
          })
        : confirm('Purge ALL scan audit rows from database?');
      if (!ok) return;
      try {
        await apiJson('/api/ops/scans', { method: 'DELETE' });
        showToast('All scan audit rows purged', 'success');
        await refreshAllRoleData();
      } catch (err) {
        showToast(`Purge failed: ${err.message}`, 'error');
      }
    });
  });

  window.refreshOpsRoleTab = refreshAllRoleData;
})();
