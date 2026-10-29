/* MORGAN site: the hologram in the hero, the mind-map demo, scroll reveals, hover tilt. No libraries, no requests. */
(() => {
  const reduce = matchMedia('(prefers-reduced-motion: reduce)').matches;

  // ---- scroll progress + reveals
  const bar = document.getElementById('progress');
  const onScroll = () => { if (!bar) return; const h = document.documentElement; bar.style.width = (h.scrollTop / Math.max(1, h.scrollHeight - h.clientHeight) * 100) + '%'; };
  addEventListener('scroll', onScroll, { passive: true }); onScroll();
  const io = new IntersectionObserver(es => es.forEach(e => { if (e.isIntersecting) { e.target.classList.add('in'); io.unobserve(e.target); } }), { rootMargin: '0px 0px -8% 0px', threshold: 0.08 });
  document.querySelectorAll('.reveal').forEach(el => io.observe(el));

  // ---- tilt cards + spotlight
  document.querySelectorAll('.tilt').forEach(card => {
    card.addEventListener('mousemove', e => {
      const r = card.getBoundingClientRect(), x = (e.clientX - r.left) / r.width, y = (e.clientY - r.top) / r.height;
      card.style.setProperty('--mx', (x * 100) + '%'); card.style.setProperty('--my', (y * 100) + '%');
      if (!reduce) card.style.transform = `perspective(900px) rotateX(${(0.5 - y) * 7}deg) rotateY(${(x - 0.5) * 9}deg) translateY(-2px)`;
    });
    card.addEventListener('mouseleave', () => { card.style.transform = ''; });
  });

  // ---- magnetic buttons
  if (!reduce) document.querySelectorAll('.btn.primary').forEach(b => {
    b.addEventListener('mousemove', e => { const r = b.getBoundingClientRect(); b.style.transform = `translate(${(e.clientX - r.left - r.width / 2) * 0.12}px, ${(e.clientY - r.top - r.height / 2) * 0.25}px)`; });
    b.addEventListener('mouseleave', () => { b.style.transform = ''; });
  });

  // ---- the hologram: 236 points of light on a Fibonacci sphere, turning; the pointer makes it scan
  const holo = document.getElementById('holo');
  if (holo) {
    const ctx = holo.getContext('2d');
    const N = 236, pts = [];
    for (let i = 0; i < N; i++) { const y = 1 - (i / (N - 1)) * 2, r = Math.sqrt(1 - y * y), a = i * 2.39996; pts.push([Math.cos(a) * r, y, Math.sin(a) * r]); }
    let yaw = 0, spin = 0.35, heat = 0, mouse = null, last = performance.now();
    const size = () => { const s = holo.clientWidth * devicePixelRatio; holo.width = s; holo.height = s; };
    size(); addEventListener('resize', size);
    holo.parentElement.addEventListener('mousemove', e => { const r = holo.getBoundingClientRect(); mouse = [(e.clientX - r.left) / r.width - 0.5, (e.clientY - r.top) / r.height - 0.5]; });
    holo.parentElement.addEventListener('mouseleave', () => { mouse = null; });
    const draw = (now) => {
      const dt = Math.min(0.05, (now - last) / 1000); last = now;
      const near = mouse ? Math.max(0, 1 - Math.hypot(mouse[0], mouse[1]) * 2.2) : 0;
      const wantSpin = 0.35 + near * 6.5, wantHeat = near * 0.9;
      spin += (wantSpin - spin) * (1 - Math.exp(-3 * dt)); heat += (wantHeat - heat) * (1 - Math.exp(-4 * dt));
      yaw += spin * dt * (reduce ? 0.3 : 1);
      const W = holo.width, c = W / 2, R = W * 0.33, tilt = 0.32;
      ctx.clearRect(0, 0, W, W);
      const glow = ctx.createRadialGradient(c, c, R * 0.2, c, c, R * 1.9);
      glow.addColorStop(0, `rgba(${79 + heat * 160},${184 - heat * 80},${255 - heat * 150},0.22)`); glow.addColorStop(1, 'rgba(79,184,255,0)');
      ctx.fillStyle = glow; ctx.fillRect(0, 0, W, W);
      const proj = pts.map(p => { let [x, y, z] = p; const cy = Math.cos(yaw), sy = Math.sin(yaw); [x, z] = [x * cy - z * sy, x * sy + z * cy]; const ct = Math.cos(tilt), st = Math.sin(tilt); [y, z] = [y * ct - z * st, y * st + z * ct]; return [c + x * R, c - y * R, (z + 1) / 2]; }).sort((a, b) => a[2] - b[2]);
      ctx.lineWidth = Math.max(1, W / 700); ctx.strokeStyle = `rgba(31,95,214,${0.18 + heat * 0.1})`;
      for (let i = 0; i < proj.length; i += 3) { for (let j = i + 1; j < Math.min(proj.length, i + 9); j++) { const d = Math.hypot(proj[i][0] - proj[j][0], proj[i][1] - proj[j][1]); if (d < R * 0.28) { ctx.beginPath(); ctx.moveTo(proj[i][0], proj[i][1]); ctx.lineTo(proj[j][0], proj[j][1]); ctx.stroke(); } } }
      for (const [x, y, d] of proj) {
        const r = W * (0.0045 + 0.006 * d), a = 0.35 + 0.65 * d;
        const col = heat > 0.02 ? `rgba(${Math.round(79 + heat * 176)},${Math.round(184 - heat * 60)},${Math.round(255 - heat * 130)},` : 'rgba(79,184,255,';
        ctx.fillStyle = col + (a * 0.35) + ')'; ctx.beginPath(); ctx.arc(x, y, r * 2.6, 0, 7); ctx.fill();
        ctx.fillStyle = d > 0.75 ? `rgba(223,247,255,${a})` : col + a + ')'; ctx.beginPath(); ctx.arc(x, y, r, 0, 7); ctx.fill();
      }
      requestAnimationFrame(draw);
    };
    requestAnimationFrame(draw);
  }

  // ---- the mind map demo: people and tools, lines for what you did with whom and where (example data, not anyone's)
  const stage = document.getElementById('mapCanvas');
  if (stage) {
    const ctx = stage.getContext('2d');
    const P = (name, min, acts) => ({ name, kind: 'person', min, acts });
    const T = (name, min) => ({ name, kind: 'tool', min });
    const X = (name, kind, min) => ({ name, kind, min });
    const people = { day: [P('Priya', 44, 12), P('Arjun', 31, 9), P('Meera', 12, 4)], week: [P('Priya', 180, 41), P('Arjun', 122, 30), P('Meera', 60, 14), P('Dev', 38, 9), P('Sam', 22, 6)], month: [P('Priya', 540, 112), P('Arjun', 410, 88), P('Meera', 210, 44), P('Dev', 150, 31), P('Sam', 90, 20), P('Nia', 70, 15), P('Rahul', 40, 9), P('Zoe', 25, 6)] };
    const tools = { day: [T('Slack', 52), T('Arc', 40), T('Warp', 28), T('Claude Code', 35)], week: [T('Slack', 220), T('Arc', 190), T('Warp', 140), T('Claude Code', 160), T('Code', 90)], month: [T('Slack', 900), T('Arc', 700), T('Warp', 520), T('Claude Code', 610), T('Code', 300), T('Mail', 120), T('Figma', 80)] };
    const things = [X('ABC-124', 'ticket', 48), X('PR #42', 'pr', 30), X('README.md', 'file', 12), X('rollout plan', 'doc', 25), X('example-repo', 'repo', 40), X('Q4 pricing', 'topic', 15)];
    const actions = ['asked about the rollout', 'reviewed the PR together', 'agreed the threshold', 'shared the design doc', 'pinged about the deploy', 'planned the sprint', 'debugged the handshake', 'read the spec with'];
    const colours = { person: '#F2C14E', tool: '#6BDBC7', ticket: '#4FB8FF', pr: '#4FB8FF', file: '#7FB3FF', doc: '#7FB3FF', repo: '#9DB7F0', topic: '#8EA0B8' };
    let scope = 'day', everything = false, nodes = [], links = [], hover = -1, selected = -1, t0 = performance.now();
    const rnd = (seed => () => { seed = (seed * 1664525 + 1013904223) % 4294967296; return seed / 4294967296; })(7);
    function build() {
      const cast = [...people[scope], ...tools[scope], ...(everything ? things : [])];
      nodes = cast.map((n, i) => ({ ...n, x: Math.cos(i * 2.39996) * (40 + 22 * Math.sqrt(i)), y: Math.sin(i * 2.39996) * (40 + 22 * Math.sqrt(i)), vx: 0, vy: 0, r: n.kind === 'tool' ? 12 + Math.sqrt(n.min) * 0.9 : 10 + Math.sqrt(n.min) * 1.1 }));
      links = [];
      const ps = nodes.filter(n => n.kind === 'person'), ts = nodes.filter(n => n.kind === 'tool'), xs = nodes.filter(n => n.kind !== 'person' && n.kind !== 'tool');
      ps.forEach((p, i) => { ts.forEach((t, j) => { if ((i + j) % 2 === 0 || j < 2) links.push({ a: nodes.indexOf(p), b: nodes.indexOf(t), w: 1 + ((i * 3 + j) % 4), label: actions[(i + j) % actions.length] }); }); });
      for (let i = 0; i < ps.length; i++) for (let j = i + 1; j < ps.length; j++) if ((i + j) % 3 !== 1) links.push({ a: nodes.indexOf(ps[i]), b: nodes.indexOf(ps[j]), w: 1 + ((i + j) % 3), label: 'talked about ' + ['the rollout', 'the deploy', 'the demo', 'hiring'][(i + j) % 4] });
      xs.forEach((x, k) => { links.push({ a: nodes.indexOf(x), b: nodes.indexOf(ps[k % ps.length]), w: 1 + (k % 3), label: ['edited', 'reviewed', 'read', 'planned'][k % 4] + ' ' + x.name + ' with' }); });
      for (let k = 0; k < 260; k++) relax();
      selected = -1; render();
    }
    function relax() {
      for (let i = 0; i < nodes.length; i++) for (let j = i + 1; j < nodes.length; j++) {
        let dx = nodes[i].x - nodes[j].x, dy = nodes[i].y - nodes[j].y; const d2 = Math.max(1, dx * dx + dy * dy), want = (nodes[i].r + nodes[j].r) * 2.2 + 36, d = Math.sqrt(d2);
        if (d < want * 2) { const f = want * want / d2 * 0.9; dx /= d; dy /= d; nodes[i].vx += dx * f; nodes[i].vy += dy * f; nodes[j].vx -= dx * f; nodes[j].vy -= dy * f; }
      }
      for (const l of links) { const a = nodes[l.a], b = nodes[l.b]; let dx = b.x - a.x, dy = b.y - a.y; const d = Math.max(1, Math.hypot(dx, dy)), rest = (a.r + b.r) * 2 + 60, f = (d - rest) * 0.03; dx /= d; dy /= d; a.vx += dx * f; a.vy += dy * f; b.vx -= dx * f; b.vy -= dy * f; }
      for (const n of nodes) { n.vx -= n.x * 0.006; n.vy -= n.y * 0.006; const s = Math.hypot(n.vx, n.vy); if (s > 60) { n.vx *= 60 / s; n.vy *= 60 / s; } n.x += n.vx * 0.9; n.y += n.vy * 0.9; n.vx *= 0.55; n.vy *= 0.55; }
    }
    let zoom = 1, cx = 0, cy = 0;
    function fit() {
      const W = stage.clientWidth, H = stage.clientHeight; if (!nodes.length) return;
      const xs = nodes.map(n => n.x), ys = nodes.map(n => n.y), w = Math.max(...xs) - Math.min(...xs) + 160, h = Math.max(...ys) - Math.min(...ys) + 140;
      zoom = Math.max(0.35, Math.min(1.4, Math.min(W / w, (H - 60) / h))); cx = (Math.max(...xs) + Math.min(...xs)) / 2; cy = (Math.max(...ys) + Math.min(...ys)) / 2;
    }
    const screen = n => [stage.clientWidth / 2 + (n.x - cx) * zoom, stage.clientHeight / 2 - 24 + (n.y - cy) * zoom];
    function render() {
      const W = stage.clientWidth, H = stage.clientHeight; stage.width = W * devicePixelRatio; stage.height = H * devicePixelRatio; ctx.setTransform(devicePixelRatio, 0, 0, devicePixelRatio, 0, 0);
      fit();
      const now = (performance.now() - t0) / 1000, pos = nodes.map(n => { const [x, y] = screen(n); return [x + Math.sin(now * 0.5 + n.r) * 1.2, y + Math.cos(now * 0.43 + n.r * 2) * 1.2]; });
      ctx.clearRect(0, 0, W, H);
      const focus = selected >= 0 ? selected : hover;
      const inFocus = i => focus < 0 || i === focus || links.some(l => (l.a === focus && l.b === i) || (l.b === focus && l.a === i));
      links.forEach((l, li) => {
        const lit = focus >= 0 && (l.a === focus || l.b === focus);
        ctx.strokeStyle = `rgba(79,184,255,${focus < 0 ? 0.16 + l.w * 0.05 : lit ? 0.7 : 0.04})`; ctx.lineWidth = Math.min(4, 0.6 + l.w * 0.6) * Math.max(0.6, zoom);
        ctx.beginPath(); ctx.moveTo(pos[l.a][0], pos[l.a][1]); ctx.lineTo(pos[l.b][0], pos[l.b][1]); ctx.stroke();
        if (reduce || (focus >= 0 && !lit)) return;
        const tt = ((now / (l.w > 2 ? 4 : 7)) + (li * 0.137) % 1) % 1, x = pos[l.a][0] + (pos[l.b][0] - pos[l.a][0]) * tt, y = pos[l.a][1] + (pos[l.b][1] - pos[l.a][1]) * tt;
        ctx.fillStyle = 'rgba(223,247,255,0.9)'; ctx.shadowColor = '#DFF7FF'; ctx.shadowBlur = 8; ctx.beginPath(); ctx.arc(x, y, 2.2, 0, 7); ctx.fill(); ctx.shadowBlur = 0;
      });
      nodes.forEach((n, i) => {
        const [x, y] = pos[i], r = n.r * zoom * (1 + 0.035 * Math.sin(now * 1.1 + i)), col = colours[n.kind] || '#4FB8FF', dim = inFocus(i) ? 1 : 0.25;
        ctx.save(); ctx.globalAlpha = dim; ctx.shadowColor = col; ctx.shadowBlur = r * (i === focus ? 2.2 : 1.3); ctx.fillStyle = col; ctx.beginPath(); ctx.arc(x, y, r, 0, 7); ctx.fill(); ctx.shadowBlur = 0;
        const g = ctx.createRadialGradient(x - r * 0.3, y - r * 0.3, 0, x, y, r); g.addColorStop(0, 'rgba(255,255,255,0.85)'); g.addColorStop(0.5, col); g.addColorStop(1, 'rgba(0,0,0,0.15)');
        ctx.fillStyle = g; ctx.beginPath(); ctx.arc(x, y, r, 0, 7); ctx.fill();
        if (i === selected) { ctx.strokeStyle = 'rgba(255,255,255,0.9)'; ctx.lineWidth = 1.5; ctx.beginPath(); ctx.arc(x, y, r + 5, 0, 7); ctx.stroke(); }
        if (r >= 8 || i === focus) { ctx.font = `${i === focus ? 600 : 500} 12px -apple-system, Helvetica, Arial`; ctx.textAlign = 'center'; ctx.fillStyle = `rgba(232,238,248,${0.92 * dim})`; ctx.shadowColor = '#000'; ctx.shadowBlur = 6; ctx.fillText(n.name, x, y + r + 15); ctx.shadowBlur = 0; }
        ctx.restore();
      });
      if (hover >= 0 && selected < 0) { const l = links.find(l => l.a === hover || l.b === hover); if (l) { const [x, y] = pos[hover]; ctx.font = '11px -apple-system, Helvetica, Arial'; ctx.fillStyle = 'rgba(147,164,188,0.9)'; ctx.textAlign = 'center'; ctx.fillText(nodes[hover].kind === 'person' ? `${nodes[hover].acts || 3} actions · ${nodes[hover].min}m` : `${nodes[hover].min}m in it`, x, y + nodes[hover].r * zoom + 29); } }
    }
    const hit = (mx, my) => { let best = -1; nodes.forEach((n, i) => { const [x, y] = screen(n); if (Math.hypot(mx - x, my - y) <= n.r * zoom + 6) best = i; }); return best; };
    stage.addEventListener('mousemove', e => { const r = stage.getBoundingClientRect(); hover = hit(e.clientX - r.left, e.clientY - r.top); stage.style.cursor = hover >= 0 ? 'pointer' : 'default'; });
    stage.addEventListener('mouseleave', () => { hover = -1; });
    stage.addEventListener('click', e => { const r = stage.getBoundingClientRect(); const h = hit(e.clientX - r.left, e.clientY - r.top); selected = h === selected ? -1 : h; inspect(); });
    function inspect() {
      const box = document.getElementById('inspector'); if (!box) return;
      if (selected < 0) { box.innerHTML = '<div class="kind">Nothing selected</div><h3>Click a person or a tool</h3><p class="muted">Every node is someone you dealt with or a tool you worked in. The lines are what you did with whom, and where. Click one to see its timeline.</p>'; return; }
      const n = nodes[selected], mine = links.filter(l => l.a === selected || l.b === selected);
      const rows = mine.slice(0, 6).map((l, i) => { const other = nodes[l.a === selected ? l.b : l.a]; const h = 9 + i * 1.5; return `<div class="t"><time>${String(Math.floor(h)).padStart(2, '0')}:${i % 2 ? '30' : '05'}</time><div>${l.label} <span class="pill${other.kind === 'tool' ? ' tool' : ''}">${other.name}</span></div></div>`; }).join('');
      box.innerHTML = `<div class="kind">${n.kind === 'tool' ? 'Tool' : n.kind}</div><h3>${n.name}</h3>
        <div class="stat"><span>Time together</span><b>${n.min >= 60 ? Math.floor(n.min / 60) + 'h ' + (n.min % 60) + 'm' : n.min + 'm'}</b></div>
        <div class="stat"><span>Actions</span><b>${mine.reduce((s, l) => s + l.w, 0)}</b></div>
        <div class="stat"><span>Acted on with</span><b>${mine.length} ${mine.length === 1 ? 'node' : 'nodes'}</b></div>
        <div class="kind" style="margin-top:8px">Timeline · example</div><div class="timeline">${rows}</div>
        <p class="muted" style="font-size:.85rem">In the app this is your real history: every action on this ${n.kind === 'tool' ? 'tool' : 'person'}, day by day, across all time.</p>`;
    }
    document.querySelectorAll('[data-scope]').forEach(b => b.addEventListener('click', () => { document.querySelectorAll('[data-scope]').forEach(x => x.classList.toggle('on', x === b)); scope = b.dataset.scope; build(); inspect(); }));
    const tg = document.getElementById('everything'); if (tg) tg.addEventListener('click', () => { everything = !everything; tg.classList.toggle('on', everything); build(); inspect(); });
    build(); inspect();
    addEventListener('resize', render);
    const loop = () => { render(); requestAnimationFrame(loop); }; if (!reduce) requestAnimationFrame(loop);
  }

  // ---- temper demo: hover the nag, the light warms; answer it, it cools
  const temper = document.getElementById('temper');
  if (temper) {
    let heat = 0; const dot = temper.querySelector('.tdot'), label = temper.querySelector('.tlabel');
    const paint = () => { const r = Math.round(79 + heat * 176), g = Math.round(184 - heat * 60), b = Math.round(255 - heat * 130); dot.style.background = `radial-gradient(circle at 35% 35%, #fff, rgb(${r},${g},${b}) 55%, rgb(${Math.round(r * 0.5)},${Math.round(g * 0.5)},${Math.round(b * 0.7)}))`; dot.style.boxShadow = `0 0 ${18 + heat * 30}px rgb(${r},${g},${b})`; label.textContent = heat < 0.3 ? 'calm' : heat < 0.65 ? 'irritated' : 'hot'; };
    temper.querySelector('.ignore').addEventListener('click', () => { heat = Math.min(1, heat + 0.25); paint(); });
    temper.querySelector('.answer').addEventListener('click', () => { heat = Math.max(0, heat - 0.5); paint(); });
    paint();
  }
})();
