const CHECKS = [
    {
        id: 'web',
        url: '/',
        label: 'WEB',
        ok: (res) => res.status === 200,
    },
    {
        id: 'db',
        url: 'http://192.168.56.12:8080/',
        label: 'DB',
        ok: (res) => res.status === 200,
    },
    {
        id: 'dns',
        url: 'http://srv2.lab.vbox:8080/',
        label: 'DNS',
        ok: (res) => res.status === 200,
    },
];

function $(id) {
    return document.getElementById(id);
}

function setStatus(id, state, msg) {
    const indicator = $(`${id}-indicator`);
    const statusEl = $(`${id}-status`);
    indicator.className = 'indicator';
    indicator.classList.add(state);
    statusEl.className = 'status-text';
    statusEl.classList.add(state);
    statusEl.textContent = msg;
}

async function checkAll() {
    const now = new Date().toLocaleTimeString();

    for (const check of CHECKS) {
        setStatus(check.id, 'loading', 'Checking...');

        try {
            const res = await fetch(check.url, { mode: 'no-cors', signal: AbortSignal.timeout(5000) });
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
