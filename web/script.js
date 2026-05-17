const CHECKS = [
    {
        id: 'web',
        url: '/',
        label: 'WEB',
        ok: (res) => res.status === 200,
    },
    {
        id: 'db',
        url: '/api/health/db',
        label: 'DB',
        ok: (res) => res.status === 200,
    },
    {
        id: 'dns',
        url: '/api/health/dns',
        label: 'DNS',
        ok: (res) => res.status === 200,
    },
    {
        id: 'sys',
        url: '/api/health/sys',
        label: 'SYS',
        ok: (res) => res.status === 200,
    },
];

function $(id) {
    return document.getElementById(id);
}

function setStatus(id, state, msg) {
    const indicator = $(`${id}-indicator`);
    const statusEl = $(`${id}-status`);
    if (indicator) {
        indicator.className = 'indicator';
        indicator.classList.add(state);
    }
    if (statusEl) {
        statusEl.className = 'status-text';
        statusEl.classList.add(state);
        statusEl.textContent = msg;
    }
}

function setBar(id, pct) {
    const bar = $(id);
    if (!bar) return;
    bar.style.width = `${pct}%`;
    bar.className = 'metric-fill';
    if (pct > 80) bar.classList.add('danger');
    else if (pct > 60) bar.classList.add('warning');
}

function fmtMb(mb) {
    if (mb >= 1024) return `${(mb / 1024).toFixed(1)}GB`;
    return `${mb}MB`;
}

async function checkSys() {
    try {
        const res = await fetch('/api/health/sys', { signal: AbortSignal.timeout(5000) });
        if (res.status !== 200) { setStatus('sys', 'offline', 'Offline'); return; }
        const d = await res.json();
        setStatus('sys', 'online', 'Online');

        setBar('sys-ram-bar', d.mem_used_pct);
        $('sys-ram-text').textContent = `${d.mem_used_pct}% (${fmtMb(d.mem_total_mb - d.mem_avail_mb)}/${fmtMb(d.mem_total_mb)})`;

        setBar('sys-dsk-bar', d.disk_used_pct);
        $('sys-dsk-text').textContent = `${d.disk_used_pct}% (${d.disk_total_gb - d.disk_free_gb}/${d.disk_total_gb}GB)`;

        $('sys-load-text').textContent = `${d.load_1m}  ${d.load_5m}  ${d.load_15m}`;
        $('sys-pg-text').textContent = `${d.pg_connections} conn · ${d.process_count} proc`;
    } catch {
        setStatus('sys', 'offline', 'Offline');
    }
}

async function checkAll() {
    const now = new Date().toLocaleTimeString();

    for (const check of CHECKS) {
        if (check.id === 'sys') { await checkSys(); continue; }
        setStatus(check.id, 'loading', 'Checking...');

        try {
            const res = await fetch(check.url, { signal: AbortSignal.timeout(5000) });
            if (check.ok(res)) {
                setStatus(check.id, 'online', 'Online');
            } else {
                setStatus(check.id, 'offline', `Error ${res.status}`);
            }
        } catch {
            setStatus(check.id, 'offline', 'Offline');
        }
    }

    $('last-checked').textContent = now;
}

checkAll();
setInterval(checkAll, 10000);
