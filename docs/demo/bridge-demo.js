/*
 * The animated Bridge windows on the docs site.
 *
 *   <bridge-demo scene="attention">A caption, shown under the window.</bridge-demo>
 *   <bridge-settings-count>What a page without scripts says instead.</bridge-settings-count>
 *
 * These are drawings, not recordings. The sizes and colors are the app's own at its default
 * settings (Theme.swift, TabCardView.swift, TabSearchView.swift, ExposeView.swift, and the CSS in
 * SidePanelPage.swift), so a change to how one of those looks belongs here too.
 *
 * A scene is a starting state and a list of beats. A beat says what happens (`say`), the shortcut
 * that does it (`keys`, still down in the next beat when `held`), the text it types into search
 * (`type`), or the click it takes (`click`), and changes the state (`set`). `still` is the beat shown
 * when a scene isn't playing. Any beat can be drawn from the state alone, which is what lets a reader
 * step through a scene, or see it still when they've asked for reduced motion.
 */
(() => {
  const esc = s => String(s).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));

  /* ── Terminal text ─────────────────────────────────────────────────────── */
  const paint = color => text => `<span style="color:var(--${color})">${esc(text)}</span>`;
  const green = paint('green'), cyan = paint('cyan'), dim = paint('comment'), orange = paint('orange'), red = paint('red'), purple = paint('purple'), clay = paint('clay');
  const prompt = (folder, command = '') => `${green('➜')}  ${cyan(folder)} ${esc(command)}`;
  const you = text => `${dim('>')} ${esc(text)}`;
  const did = (tool, target) => `${green('●')} <b>${esc(tool)}</b>(${esc(target)})`;
  const got = text => dim(`  └ ${text}`);
  const said = text => `● ${esc(text)}`;
  const busy = text => `${clay('✻')} ${clay(text)} ${dim('(esc to interrupt)')}`;

  const STOREFRONT = [
    you('Cart totals drop the discount when I remove a coupon'), '',
    did('Read', 'src/cart/totals.ts'), got('Read 214 lines'), '',
    said('The coupon check runs before the discount is applied.'), '',
    did('Update', 'src/cart/totals.ts'), got('Added 3 lines, removed 1 line'), '',
  ];
  const LEDGER = [
    you('Ship the August migration to staging'), '',
    did('Read', 'migrations/0042_august.sql'), got('Read 61 lines'), '',
    did('Bash', 'just migrate --dry-run'), got('3 tables, 0 rows dropped'), '',
  ];
  const ASKS = [
    '<b>Bash command</b>', '  just migrate --env staging', '',
    'Do you want to proceed?', `${purple('❯ 1. Yes')}`, '  2. No, and say what to do differently',
  ];
  const DOCS = [you('Rewrite the quickstart'), '', did('Update', 'docs/quickstart.md'), got('Added 22 lines, removed 41 lines'), '', said('Done. It is half as long.'), '', dim('>')];

  const agents = () => ({
    tabs: [
      { id: 'k7m2xa', title: 'storefront', sub: 'Cart totals drop the discount', color: 'working', folder: '~/src/storefront', panes: [[...STOREFRONT, busy('Running the cart tests…')]] },
      { id: 'q4wn8c', title: 'ledger', sub: 'Ship the August migration', color: 'working', folder: '~/src/ledger', panes: [[...LEDGER, busy('Checking the plan…')]] },
      { id: 'b9tz5e', title: 'handbook', sub: 'Rewrite the quickstart', color: 'idle', folder: '~/src/handbook', panes: [DOCS.slice()] },
    ],
    sel: 0, before: 1, pinned: true,
  });
  const block = s => Object.assign(s.tabs[1], { color: 'blocked', lead: '🔒', panes: [[...LEDGER, ...ASKS]] });
  const allow = s => Object.assign(s.tabs[1], { color: 'working', lead: '', panes: [[...LEDGER, did('Bash', 'just migrate --env staging'), got('Running…'), '', busy('Migrating…')]] });
  const go = (s, index, toast = true) => { s.before = s.sel; s.sel = index; s.toast = toast ? index : null; };

  /* The keys a Mac keyboard names in words. */
  const WORDS = { '⌘': 'command', '⇧': 'shift', '⏎': 'return' };

  /* ── Scenes ────────────────────────────────────────────────────────────── */
  const SCENES = {
    attention: {
      still: 2,
      start: agents,
      beats: [
        { say: 'Three Claude Code sessions, one per tab. Orange is working, gray is idle.' },
        { say: 'ledger stops to ask permission. Its tab turns red, and nothing covers your work.', set: block },
        { say: '⌘2 goes to it.', keys: ['⌘', '2'], set: s => go(s, 1) },
        { say: 'Return says yes, and it goes back to work.', keys: ['⏎'], set: s => { s.toast = null; allow(s); } },
        { say: '⌘1, and you’re back where you were.', keys: ['⌘', '1'], set: s => go(s, 0) },
      ],
    },
    quiet: {
      still: 2,
      start: agents,
      beats: [
        { say: 'One row and one dot for each session. The only color is what a session is doing.' },
        { say: '⌘/ puts it away. Each tab’s number stays on the left edge.', keys: ['⌘', '/'], set: s => { s.pinned = false; } },
        { say: 'A session needs you. Its number turns red.', set: block },
        { say: '⌘2 goes there, and names the tab for a moment. The sidebar stays hidden.', keys: ['⌘', '2'], set: s => go(s, 1) },
        { say: 'Return answers it.', keys: ['⏎'], set: s => { s.toast = null; allow(s); } },
        { say: '⌘/ brings the sidebar back.', keys: ['⌘', '/'], set: s => { s.pinned = true; } },
      ],
    },
    search: {
      still: 3,
      start: () => ({ ...agents(), dirs: ['~/src/invoices', '~/src/inventory-api', '~/src/storefront/cart-emails'] }),
      beats: [
        { say: 'You’re in storefront, and you want the tab you just left.' },
        { say: '⌘P lists every tab. The one you were in last is already chosen.', keys: ['⌘', 'P'], set: s => { s.search = ''; } },
        { say: 'So Return goes straight back to it.', keys: ['⏎'], set: s => { s.search = null; go(s, 1); } },
        { say: '⌘P again, and type any word of a tab’s name, folder, or task.', keys: ['⌘', 'P'], type: 'quick', set: s => { s.toast = null; s.search = ''; } },
        { say: 'Return goes to the first match.', keys: ['⏎'], set: s => { s.search = null; go(s, 2); } },
        { say: 'It finds folders too, the ones zoxide knows you use.', keys: ['⌘', 'P'], type: 'invo', set: s => { s.toast = null; s.search = ''; } },
        { say: 'Return opens a new tab in that folder.', keys: ['⏎'], set: s => {
          s.search = null;
          s.tabs.push({ id: 'h3vd6y', title: 'invoices', sub: '~/src/invoices', folder: '~/src/invoices', panes: [[prompt('invoices')]] });
          go(s, 3, false);
        } },
      ],
    },
    keys: {
      still: 1,
      start: agents,
      beats: [
        { say: 'Nothing on screen but the work.' },
        { say: 'Hold ⌘, and everything with a shortcut shows it.', keys: ['⌘'], held: true, hold: 4200, set: s => { s.cmd = true; } },
        { say: 'Still holding, press 3.', keys: ['⌘', '3'], held: true, set: s => go(s, 2) },
        { say: 'Let go, and the hints are gone.', set: s => { s.cmd = false; s.toast = null; } },
      ],
    },
    expose: {
      still: 1,
      height: 600,
      start: () => {
        const s = agents();
        s.tabs.push({ id: 'h3vd6y', title: 'invoices', sub: '~/src/invoices', folder: '~/src/invoices', panes: [[prompt('invoices', 'just test'), 'Executed 48 tests, 0 failures', '', prompt('invoices')]] });
        block(s);
        return s;
      },
      beats: [
        { say: 'Four tabs, and you can’t remember which one you want.' },
        { say: '⌘` shows them all at once, live.', keys: ['⌘', '`'], hold: 3600, set: s => { s.expose = 0; } },
        { say: 'The arrows move between them.', keys: ['→'], set: s => { s.expose = 1; } },
        { say: '↓ goes down a row.', keys: ['↓'], hold: 1500, set: s => { s.expose = 3; } },
        { say: 'Return goes to the one you’re on.', keys: ['⏎'], set: s => { s.expose = null; go(s, 3); } },
      ],
    },
    familiar: {
      still: 2,
      start: () => ({
        tabs: [
          { id: 'k7m2xa', title: 'storefront', sub: '~/src/storefront', folder: '~/src/storefront', panes: [[prompt('storefront', 'git status --short'), ' M src/cart/totals.ts', '', prompt('storefront')]] },
          { id: 'b9tz5e', title: 'handbook', sub: '~/src/handbook', folder: '~/src/handbook', panes: [[prompt('handbook')]] },
        ],
        sel: 0, before: 1, pinned: true,
      }),
      beats: [
        { say: 'A shell in storefront.' },
        { say: '⌘T opens a tab in the folder you’re in.', keys: ['⌘', 'T'], set: s => {
          s.tabs.push({ id: 'q4wn8c', title: 'storefront', sub: '~/src/storefront', folder: '~/src/storefront', panes: [[prompt('storefront')]] });
          go(s, 2, false);
        } },
        { say: '⌘D splits the pane, in the same folder.', keys: ['⌘', 'D'], set: s => { s.tabs[2].panes.push([prompt('storefront')]); s.tabs[2].focus = 1; } },
        { say: '⌘W closes the tab.', keys: ['⌘', 'W'], set: s => { s.closed = s.tabs.pop(); go(s, 1); } },
        { say: 'Too soon? ⇧⌘T brings it back, split and all.', keys: ['⇧', '⌘', 'T'], set: s => { s.tabs.push(s.closed); go(s, 2); } },
      ],
    },
    quit: {
      still: 1,
      start: agents,
      beats: [
        { say: 'Two sessions are mid-task.' },
        { say: '⌘Q quits without asking, because your agents keep running.', keys: ['⌘', 'Q'], hold: 3400, set: s => { s.quit = true; } },
        { say: 'While Bridge is closed, storefront finishes its work.', hold: 3000, set: s => {
          Object.assign(s.tabs[0], { color: 'idle', panes: [[...STOREFRONT, did('Bash', 'npm test -- cart'), got('41 passed'), '', said('Fixed. The discount now survives removing a coupon.'), '', dim('>')]] });
        } },
        { say: 'Open Bridge again: the same tabs, in the same order, still attached.', click: 'dock', set: s => { s.quit = false; } },
      ],
    },
    settings: {
      still: 1,
      height: 905,
      names: ['Terminal font', 'Font size', 'Ligatures', 'Interface scale', 'Active pane highlight', 'Calendar page (⌘J)', 'Editor (⌘-click)'],
      start: () => ({ ...agents(), size: 15 }),
      beats: [
        { say: 'The text is a little small.' },
        { say: '⌘, opens every setting there is.', keys: ['⌘', ','], hold: 3800, set: s => { s.settings = true; } },
        { say: 'Click + and the whole window grows with the text.', click: 'size', set: s => { s.size = 16; } },
        { say: 'The line under each setting is what config.kdl now says.', click: 'size', set: s => { s.size = 17; } },
        { say: 'Escape puts the card away.', keys: ['esc'], set: s => { s.settings = false; } },
      ],
    },
  };

  /* ── What search finds (TabSearch.swift) ───────────────────────────────── */
  const PAGES = [
    { icon: 'info', title: 'Session', detail: 'The selected tab’s agents and their events', key: '⌘I', terms: 'session agents events info' },
    { icon: 'calendar', title: 'Calendar', detail: 'Today’s meetings', key: '⌘J', terms: 'calendar today meetings' },
  ];
  function find(state, query) {
    const words = query.toLowerCase().split(/\s+/).filter(Boolean);
    const holds = text => words.every(word => text.toLowerCase().includes(word));
    const tabs = state.tabs.filter(t => holds(`${t.title} ${t.sub} ${t.folder}`))
      .map(t => ({ color: t.color, title: [t.lead, t.title].filter(Boolean).join(' '), detail: t.sub }));
    if (!words.length) return { list: tabs, pages: [], chosen: Math.min(state.before, tabs.length - 1) };
    const dirs = (state.dirs || []).filter(holds).map(d => ({ icon: 'folder', title: d.split('/').pop(), detail: d }));
    return { list: [...tabs, ...dirs].slice(0, 6), pages: PAGES.filter(p => holds(p.terms)), chosen: 0 };
  }

  /* ── Icons ─────────────────────────────────────────────────────────────── */
  const PIN = 'M9 10.76a2 2 0 0 1-1.11 1.79l-1.78.9A2 2 0 0 0 5 15.24V16a1 1 0 0 0 1 1h12a1 1 0 0 0 1-1v-.76a2 2 0 0 0-1.11-1.79l-1.78-.9A2 2 0 0 1 15 10.76V7a1 1 0 0 1 1-1 2 2 0 0 0 0-4H8a2 2 0 0 0 0 4 1 1 0 0 1 1 1z';
  const svg = (size, body, extra = '') => `<svg width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" ${extra}>${body}</svg>`;
  const ICONS = {
    pinOutline: svg(14, `<path d="M12 17v5"/><path d="${PIN}"/>`),
    plus: svg(17, '<path d="M12 4v16M4 12h16"/>'),
    calendar: svg(16, '<rect x="3.5" y="5" width="17" height="15.5" rx="2.5"/><path d="M3.5 9.5h17"/>'),
    folder: svg(16, '<path d="M3 18V6.5A1.5 1.5 0 0 1 4.5 5h4l2 2.5h9A1.5 1.5 0 0 1 21 9v9a1.5 1.5 0 0 1-1.5 1.5h-15A1.5 1.5 0 0 1 3 18z"/>'),
    info: svg(16, '<circle cx="12" cy="12" r="8.5"/><path d="M12 11v5M12 8v.01"/>'),
    sidebar: svg(18, '<rect x="3" y="5" width="18" height="14" rx="2.5"/><path d="M9 5v14"/>'),
    close: svg(18, '<path d="M6 6l12 12M18 6L6 18"/>'),
    chevron: svg(14, '<path d="M6 9l6 6 6-6"/>'),
    pause: '<svg width="14" height="14" viewBox="0 0 14 14" fill="currentColor"><rect x="2.5" y="1.5" width="3.2" height="11" rx="1"/><rect x="8.3" y="1.5" width="3.2" height="11" rx="1"/></svg>',
    play: '<svg width="14" height="14" viewBox="0 0 14 14" fill="currentColor"><path d="M3 1.9v10.2a.8.8 0 0 0 1.2.7l8.2-5.1a.8.8 0 0 0 0-1.4L4.2 1.2A.8.8 0 0 0 3 1.9z"/></svg>',
  };

  const CSS = `
:host { display: block; margin: 1.75em 0 2.25em; --green:#50fa7b; --cyan:#8be9fd; --comment:#8490b8; --orange:#ffb86c; --red:#ff5555; --purple:#bd93f9; --clay:#d97757; --outline:#6272a4; }
:host([hidden]) { display: none; }
* { box-sizing: border-box; }
.stage { position: relative; overflow: hidden; border-radius: 10px; }
.scaled { position: absolute; left: 0; top: 0; transform-origin: 0 0; }

/* The window: one flat surface, the terminal a card on it. */
.window {
  position: absolute; inset: 0; overflow: hidden; border-radius: 12px; background: #1e1f29; color: #f8f8f2;
  border: 1px solid #4b4e63; font: 18px/1.3 -apple-system, "SF Pro Text", system-ui, "Segoe UI", sans-serif;
  -webkit-font-smoothing: antialiased; transition: opacity .3s, transform .3s; text-align: left;
}
.quit .window { opacity: 0; transform: scale(.97); }
.lights { position: absolute; left: 14px; top: 12px; display: flex; gap: 8px; z-index: 6; }
.lights i { width: 12px; height: 12px; border-radius: 50%; background: #ff5f57; }
.lights i:nth-child(2) { background: #febc2e; } .lights i:nth-child(3) { background: #28c840; }

.side { position: absolute; left: 0; top: 0; bottom: 0; width: var(--side); z-index: 1; transition: transform .24s ease; }
.unpinned .side { transform: translateX(-100%); }
/* Tabs and settings are sized as a share of the terminal's font, so they grow with it. */
.tabs, .settings { zoom: var(--grow, 1); }
.pin { position: absolute; right: 14px; top: 9px; height: 20px; display: flex; align-items: center; gap: 5px; color: #f8f8f2; }
.key { font-size: 15.5px; color: #a9adc1; opacity: 0; font-variant-numeric: tabular-nums; }
.cmd .key { opacity: 1; }
.tabs { position: absolute; left: 8px; right: 8px; top: 36px; }
.tab { position: relative; height: 64px; margin-bottom: 2px; padding: 8px 12px 0 26px; border-radius: 7px; color: #a9adc1; }
.tab.sel { background: #282a36; color: #f8f8f2; font-weight: 600; border-radius: 8px 0 0 8px; box-shadow: inset 1.5px 0 var(--outline), inset 0 1.5px var(--outline), inset 0 -1.5px var(--outline); }
/* The selected tab runs into the terminal, over its border, and flares into its edge, outlined up to it. */
.tab.sel::after { content: ''; position: absolute; left: 100%; top: -8px; bottom: -8px; width: 9px; background: radial-gradient(circle at 0 0, transparent 7.5px, var(--outline) 8px 9px, #282a36 9.5px) 0 0 / 9px 9.5px no-repeat, radial-gradient(circle at 0 100%, transparent 7.5px, var(--outline) 8px 9px, #282a36 9.5px) 0 100% / 9px 9.5px no-repeat, linear-gradient(#282a36, #282a36) 0 9.5px / 100% calc(100% - 19px) no-repeat; }
.unpinned .tab.sel { background: rgba(255,255,255,.14); border-radius: 7px; box-shadow: inset 0 0 0 1.5px var(--outline); } .unpinned .tab.sel::after { display: none; }
.tab .t { display: flex; align-items: center; height: 25px; }
.tab .name { flex: 1; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.tab .key { font-weight: 400; }
.tab .s { font-size: 16px; font-weight: 400; line-height: 22px; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; color: #6f7390; }
.tab.sel .s { color: #a9adc1; }
.tab.blocked .s { color: #ff8684; }
.dot { width: 7px; height: 7px; border-radius: 50%; flex: none; visibility: hidden; }
.tab .dot { position: absolute; left: 10px; top: 17px; }
.dot.idle { visibility: visible; background: #8b8fa0; opacity: .55; }
.dot.working { visibility: visible; background: #ffb86c; }
.dot.blocked { visibility: visible; background: #ff5555; box-shadow: 0 0 8px 1px #ff5555; }
.playing .tab .dot.working, .playing .tab .dot.blocked, .playing .left .dot.working { animation: pulse 1.4s ease-in-out infinite alternate; }
@keyframes pulse { to { opacity: .45; } }
.new { display: flex; align-items: center; gap: 4px; height: 42px; padding: 0 12px 0 5px; color: #a9adc1; opacity: 0; }
.new .name { flex: 1; } .cmd .new, .near .new { opacity: 1; }

/* Each tab's number, in a box where its row was. */
.rail { position: absolute; left: 3px; top: 36px; z-index: 1; display: grid; gap: 2px; zoom: var(--grow, 1); opacity: 0; transition: opacity .2s; }
.unpinned .rail { opacity: 1; }
.rail i { position: relative; width: 21px; height: 64px; display: grid; place-items: center; border-radius: 6px; background: rgba(255,255,255,.065); color: #a9adc1; font: 600 13px -apple-system, system-ui, sans-serif; font-variant-numeric: tabular-nums; }
.rail i.working { background: rgba(255,184,108,.16); color: #ffb86c; }
.rail i.blocked { background: #ff5555; color: #282a36; }
.rail i.sel { width: 25px; padding-right: 4px; background: #282a36; color: #f8f8f2; border-radius: 6px 0 0 6px; box-shadow: inset 1.5px 0 var(--outline), inset 0 1.5px var(--outline), inset 0 -1.5px var(--outline); }
.rail i.sel.working { color: #ffb86c; } .rail i.sel.blocked { color: #ff5555; }
.rail i.sel::after { content: ''; position: absolute; right: 0; top: -6px; bottom: -6px; width: 6px; background: radial-gradient(circle at 0 0, transparent 5.5px, var(--outline) 6px 7px, #282a36 7.5px) 0 0 / 6px 7.5px no-repeat, radial-gradient(circle at 0 100%, transparent 5.5px, var(--outline) 6px 7px, #282a36 7.5px) 0 100% / 6px 7.5px no-repeat, linear-gradient(#282a36, #282a36) 0 7.5px / 100% calc(100% - 15px) no-repeat; }
.rail b { display: none; font-weight: inherit; } .cmd .rail b { display: block; }
.rail span { text-align: center; line-height: 16px; }

.card { position: absolute; left: var(--side); right: 8px; top: 8px; bottom: 8px; border-radius: 10px; background: #282a36; border: 1px solid rgba(255,255,255,.07); overflow: hidden; transition: left .24s ease, top .24s ease; }
/* Below the lights, its corner square where the first tab runs into it. */
.unpinned .card { left: calc(27px * var(--grow, 1)); top: 28px; border-top-left-radius: 0; }
.panes { position: absolute; inset: 0; display: flex; font: var(--size, 15px)/1.42 'JetBrains Mono', Menlo, monospace; color: #f8f8f2; }
.pane { flex: 1; min-width: 0; padding: 10px 10px; overflow: hidden; }
.pane + .pane { border-left: 1px solid #50fa7b; }
/* The pane with the focus, lit as active-pane does by default, its cells short of the edges. */
.pane.active { background: linear-gradient(#343641, #343641) 4px 6px / calc(100% - 8px) calc(100% - 12px) no-repeat; }
.line { min-height: 1.42em; white-space: pre-wrap; overflow-wrap: anywhere; }
.line b { font-weight: 500; }
.playing .line.fresh { animation: print .01s linear both; animation-delay: var(--wait); }
@keyframes print { from { opacity: 0; } }
.cursor::after { content: ""; display: inline-block; width: .6em; height: 1.2em; margin-left: 1px; vertical-align: -.22em; background: #f8f8f2; }

.toast { position: absolute; left: 50%; top: 50%; transform: translate(-50%, -50%); display: flex; align-items: center; gap: 16px; height: 64px; padding: 0 31px 0 28px; border-radius: 32px; background: #44475a; border: 1px solid rgba(255,255,255,.07); font-size: 24px; font-weight: 500; white-space: nowrap; opacity: 0; transition: opacity .18s; }
.toast.on { opacity: 1; }
.toast .count { color: #a9adc1; font-weight: 400; font-variant-numeric: tabular-nums; }
.toast kbd { font: 600 23px -apple-system, system-ui, sans-serif; padding: 6px 12px; border-radius: 10px; border: 1px solid rgba(169,173,193,.35); background: rgba(255,255,255,.06); }
.corner { position: absolute; top: 10px; display: flex; align-items: center; gap: 7px; opacity: 0; transition: opacity .12s; color: #a9adc1; }
.corner.right { right: 10px; } .corner.left-top { left: 10px; }
.cmd .corner.right, .cmd.unpinned .corner.left-top { opacity: 1; }
.corner span { display: flex; align-items: center; gap: 4px; height: 30px; padding: 0 11px; border-radius: 6px; font-size: 16px; font-weight: 500; background: #44475a; border: 1px solid rgba(255,255,255,.07); }
.corner .cal { height: 42px; border-radius: 8px; color: #8d91ab; } .corner svg { width: 18px; height: 18px; }

.over { position: absolute; left: 50%; top: 58px; width: min(560px, calc(100% - 24px)); transform: translateX(-50%); border-radius: 12px; background: #1e1f29; border: 1px solid rgba(255,255,255,.1); box-shadow: 0 14px 40px rgba(0,0,0,.45); overflow: hidden; visibility: hidden; opacity: 0; transition: opacity .12s; }
.over.on { visibility: visible; opacity: 1; }
.field { height: 45px; display: flex; align-items: center; padding: 0 18px; border-bottom: 1px solid rgba(255,255,255,.07); font-size: 16px; }
.hint { color: #7f83a0; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.caret { width: 1.5px; height: 20px; background: #6c8cff; }
.rows { padding: 4px 6px; }
.hit { display: grid; grid-template-columns: 20px 1fr auto; align-items: start; height: 44px; padding: 5px 12px 0 8px; border-radius: 7px; font-size: 14px; line-height: 18px; }
.hit.on { background: rgba(255,255,255,.065); }
.hit .dot { margin: 6px 0 0 4px; } .hit svg { color: #a9adc1; margin-top: 1px; }
.hit b { font-weight: 500; } .hit small { display: block; font-size: 12.5px; color: #a9adc1; line-height: 16px; } .hit em { font-style: normal; font-size: 12px; color: #7f83a0; }
.rows hr { border: 0; border-top: 1px solid rgba(255,255,255,.07); margin: 4px -6px; }

.expose { position: absolute; inset: 0; z-index: 5; background: #1e1f29; visibility: hidden; opacity: 0; transition: opacity .12s; }
.expose.on { visibility: visible; opacity: 1; }
.filter { width: min(420px, 60%); height: 36px; margin: 24px auto; border-radius: 18px; border: 1px solid rgba(255,255,255,.1); background: rgba(255,255,255,.045); display: flex; align-items: center; padding: 0 16px; font-size: 14px; color: #7f83a0; }
.pics { display: grid; justify-content: center; gap: 16px 24px; }
.pic { width: var(--w); }
.shot { position: relative; height: var(--h); border-radius: 7px; overflow: hidden; background: #282a36; border: 1px solid rgba(255,255,255,.1); }
.pic.on .shot { box-shadow: 0 0 0 2.5px #dcdde2; }
.shot .panes { right: auto; bottom: auto; transform-origin: 0 0; }
.cap { display: grid; grid-template-columns: 14px 1fr auto; font-size: 13px; line-height: 17px; padding-top: 6px; height: 42px; align-items: start; }
.cap .dot { margin-top: 5px; } .cap b { font-weight: 500; }
.cap small { display: block; font-size: 11.5px; color: #a9adc1; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; } .cap div { min-width: 0; } .cap em { font-style: normal; font-size: 11.5px; color: #8d91ab; }

.settings { top: calc(40px / var(--grow, 1)); padding: 14px 22px 20px; }
.settings h4 { margin: 0; font-size: 18px; font-weight: 600; color: #a9adc1; display: flex; justify-content: space-between; align-items: center; }
.settings h4 svg { color: #f8f8f2; }
.settings .search { height: 38px; margin: 14px -8px 8px; border-radius: 10px; background: rgba(255,255,255,.07); display: flex; align-items: center; padding: 0 14px; font-size: 17px; }
.set { display: grid; grid-template-columns: 1fr auto; gap: 3px 12px; align-items: center; padding: 12px 0; border-bottom: 1px solid rgba(255,255,255,.07); color: #a9adc1; }
.set code { grid-column: 1 / -1; font: 14px/1.4 "SF Mono", ui-monospace, Menlo, monospace; color: #7f83a0; }
.ctl { display: flex; align-items: center; gap: 10px; height: 30px; padding: 0 12px; border-radius: 9px; background: rgba(255,255,255,.06); color: #f8f8f2; font-size: 17px; }
.ctl i { font-style: normal; color: #a9adc1; } .ctl .plus { padding: 0 6px; margin-right: -6px; border-radius: 6px; }
.edit { margin-top: 10px; display: flex; align-items: center; gap: 14px; color: #7f83a0; font-size: 14px; } .edit b { font-weight: 400; font-size: 17px; padding: 6px 16px; border-radius: 9px; background: rgba(255,255,255,.08); color: #f8f8f2; white-space: nowrap; }
.toggle { width: 42px; height: 25px; border-radius: 13px; background: rgba(255,255,255,.14); padding: 3px; } .toggle::after { content: ""; display: block; width: 19px; height: 19px; border-radius: 50%; background: #d7d9e4; }
.toggle.lit { background: #6c8cff; } .toggle.lit::after { margin-left: 17px; background: #fff; }
.slide { grid-column: 1 / -1; position: relative; height: 22px; margin: 0 8px; } .slide::before, .slide::after { content: ""; position: absolute; top: 9px; height: 4px; border-radius: 2px; left: 0; right: 0; background: rgba(255,255,255,.1); } .slide::after { right: auto; width: 46.7%; background: #6c8cff; }
.slide i { position: absolute; z-index: 1; left: 46.7%; top: 0; width: 22px; height: 22px; margin-left: -11px; border-radius: 50%; background: #f4f5fa; box-shadow: 0 0 0 5px #1e1f29; }

/* While Bridge is closed: the sessions, still running without it. */
.left { position: absolute; inset: 0; display: grid; place-content: center; justify-items: center; gap: 26px; opacity: 0; transition: opacity .3s; font: 15px/1.4 'JetBrains Mono', Menlo, monospace; color: var(--color-text, #f8f8f2); border: 1px dashed var(--sidebar-border-color, #6272a4); border-radius: 12px; }
.quit .left { opacity: 1; }
.left p { margin: 0; font: 500 17px -apple-system, system-ui, sans-serif; }
.left ul { list-style: none; margin: 0; padding: 0; display: grid; gap: 9px; } .left li { display: grid; grid-template-columns: 22px 11em 7.5em 5em; align-items: center; white-space: nowrap; }
.left .dot { box-shadow: none; }
.left img { width: 68px; height: 68px; }
.dock { padding: 6px; border-radius: 20px; transition: background .2s; } 

/* Under the window: what just happened, and the keys that did it. */
.strip { padding: 10px 2px 0; color: var(--color-text, #f8f8f2); }
.say { margin: 0; min-height: 3em; line-height: 1.5; display: flex; align-items: center; text-wrap: pretty; }

/* The keys being pressed, over the middle of the window: a Mac keyboard's white caps, legends and
   all, so they read as the reader's hands and not as part of Bridge. */
.keys { position: absolute; left: 50%; top: 50%; z-index: 8; transform: translate(-50%, -50%); display: flex; gap: 8px; opacity: 0; transition: opacity .4s ease-in; pointer-events: none; }
.keys.on { opacity: 1; transition: opacity .16s ease-out; }
.keycap { position: relative; width: 76px; height: 76px; border-radius: 12px; background: #fbfbfa; color: #33353f; border: 1px solid #c9cad2; box-shadow: 0 5px 0 #b4b6c1, 0 14px 30px rgba(0,0,0,.45); display: grid; place-items: center; font: 400 30px/1 -apple-system, "SF Pro Text", system-ui, sans-serif; transition: transform .09s, box-shadow .09s; }
.keycap.down { transform: translateY(4px); box-shadow: 0 1px 0 #b4b6c1, 0 6px 14px rgba(0,0,0,.45); }
.keycap.worded { width: 112px; } .keycap.worded b { position: absolute; right: 12px; top: 10px; font-weight: 400; font-size: 22px; }
.keycap small { position: absolute; right: 12px; bottom: 11px; font-size: 16px; }
.pointer { position: absolute; z-index: 8; width: 30px; height: 30px; margin: -3px 0 0 -6px; opacity: 0; transition: opacity .2s, transform .09s; transform-origin: 6px 3px; pointer-events: none; }
.pointer.on { opacity: 1; } .pointer.down { transform: scale(.82); }
.bar { margin-top: 8px; display: flex; flex-wrap: wrap; align-items: center; gap: 2px; border-top: 1px solid var(--border-color, #44475a); padding-top: 6px; }
button { font: inherit; color: inherit; background: none; border: 0; cursor: pointer; border-radius: 6px; padding: 0; width: 28px; height: 28px; display: inline-grid; place-items: center; }
button:hover { background: var(--toggle-bg-hover, rgba(255,255,255,.12)); }
button:focus-visible { outline: 2px solid var(--theme-color, #bd93f9); outline-offset: 1px; }
.step::before { content: ""; width: 9px; height: 9px; border-radius: 50%; border: 1.5px solid var(--form-element-border-color, #b1b9d2); }
.step.past::before { background: var(--form-element-border-color, #b1b9d2); }
.step[aria-current]::before { background: var(--theme-color, #bd93f9); border-color: var(--theme-color, #bd93f9); transform: scale(1.25); }
.tally { margin-left: auto; white-space: nowrap; font-variant-numeric: tabular-nums; font-size: .92em; }
.about { margin: 6px 2px 0; font-size: .92em; line-height: 1.5; color: var(--color-text, #f8f8f2); }
/* The text keeps room for a scene's longest step, so the page below doesn't move as it plays. */
.root { container-type: inline-size; }
@container (min-width: 700px) { .say { min-height: 1.5em; } }
@container (max-width: 560px) { .say { min-height: 4.5em; } }
@media (prefers-reduced-motion: reduce) { *, *::before, *::after { animation: none !important; transition: none !important; } }
`;

  class BridgeDemo extends HTMLElement {
    connectedCallback() {
      if (!this.shadowRoot) this.build();
      this.observer = new IntersectionObserver(([entry]) => {
        this.visible = entry.isIntersecting;
        if (this.visible && !this.stopped) this.play(); else this.halt();
      }, { threshold: 0.45 });
      this.observer.observe(this.$('.stage'));
      this.resizer = new ResizeObserver(() => this.fit());
      this.resizer.observe(this);
    }

    disconnectedCallback() {
      this.halt();
      this.observer?.disconnect();
      this.resizer?.disconnect();
    }

    $(selector) { return this.shadowRoot.querySelector(selector); }

    build() {
      this.scene = SCENES[this.getAttribute('scene')] || SCENES.attention;
      this.stopped = matchMedia('(prefers-reduced-motion: reduce)').matches;
      this.attachShadow({ mode: 'open' }).innerHTML = `<style>${CSS}</style>
        <div class="root">
          <div class="stage" aria-hidden="true"><div class="scaled">
            <div class="left"><p>Bridge is closed. Its sessions aren’t.</p><ul></ul><div class="dock"><img src="favicon.svg" alt=""></div></div>
            <div class="window">
              <div class="lights"><i></i><i></i><i></i></div>
              <div class="rail"></div>
              <div class="side"><div class="pin"><span class="key">⌘/</span>${ICONS.sidebar}</div><div class="tabs"></div></div>
              <div class="card">
                <div class="panes"></div>
                <div class="corner left-top"><span>${ICONS.pinOutline}⌘/</span></div>
                <div class="corner right"><span>⌘J</span><span class="cal">${ICONS.calendar}</span></div>
                <div class="toast"></div>
                <div class="over find"></div>
                <div class="over settings"></div>
              </div>
              <div class="expose"></div>
            </div>
            <div class="keys"></div>
            <svg class="pointer" viewBox="0 0 30 30"><path d="M6 3v19l4.6-4.3 3 7 3.4-1.5-3-6.8h6.5z" fill="#111" stroke="#fff" stroke-width="1.6" stroke-linejoin="round"/></svg>
          </div></div>
          <div class="strip">
            <p class="say"></p>
            <div class="bar"><button class="toggle-play"></button>${this.scene.beats.map((b, i) => `<button class="step" data-step="${i}" aria-label="Step ${i + 1}: ${esc(b.say)}"></button>`).join('')}<span class="tally"></span></div>
          </div>
          <div class="about"><slot></slot></div>
        </div>`;
      this.root = this.$('.root');
      this.size = { w: 980, h: this.scene.height || 480, card: 724 };
      this.fit();
      this.$('.bar').addEventListener('click', e => {
        const button = e.target.closest('button');
        if (!button) return;
        if (button.dataset.step) { this.stopped = true; this.halt(); this.enter(+button.dataset.step); }
        else if (this.running) { this.stopped = true; this.halt(); }
        else { this.stopped = false; this.play(); }
      });
      // Still, a scene rests on the beat with the most to see; playing, it starts from the first.
      this.show(this.stopped ? this.scene.still : 0);
      if (!this.stopped) this.next = 0;
      this.setRunning(false);
    }

    /* The window keeps Bridge's own point sizes and is scaled to the column. */
    fit() {
      const width = this.clientWidth;
      if (!width) return;
      const narrow = width < 560;
      const w = narrow ? 620 : 980, h = this.scene.height || (narrow ? 500 : 480), k = width / w;
      const scaled = this.$('.scaled');
      Object.assign(scaled.style, { width: `${w}px`, height: `${h}px`, transform: `scale(${k})` });
      scaled.style.setProperty('--side', narrow ? '200px' : '248px');
      this.$('.stage').style.height = `${h * k}px`;
      this.size = { w, h, card: w - (narrow ? 200 : 248) - 8 };
      if (this.state) this.draw();
    }

    stateAt(index) {
      const state = this.scene.start();
      this.scene.beats.slice(0, index + 1).forEach((beat, i) => {
        beat.set?.(state);
        if (beat.type) state.search = beat.type;
      });
      return state;
    }

    tally(index) {
      let keys = 0, clicks = 0;
      this.scene.beats.slice(0, index + 1).forEach(b => {
        if (b.keys) keys += 1;
        if (b.type) keys += b.type.length;
        if (b.click) clicks += 1;
      });
      const count = (n, noun) => `${n} ${noun}${n === 1 ? '' : 's'}`;
      return `${count(keys, 'keystroke')}, ${count(clicks, 'click')}`;
    }

    /* Says which beat this is, under the window. */
    describe(index) {
      this.index = index;
      this.next = (index + 1) % this.scene.beats.length;
      this.$('.say').textContent = this.scene.beats[index].say;
      this.$('.tally').textContent = this.tally(index);
      this.shadowRoot.querySelectorAll('.step').forEach((dot, i) => {
        dot.classList.toggle('past', i < index);
        i === index ? dot.setAttribute('aria-current', 'step') : dot.removeAttribute('aria-current');
      });
    }

    paint(state) {
      this.state = state;
      this.draw();
    }

    /* Draws one beat, finished. */
    show(index) {
      this.describe(index);
      this.paint(this.stateAt(index));
      this.release();
    }

    /* Goes into a beat as a person would: the keys come up over the window as it was, go down, and
       Bridge answers. `then` carries on from there; without it, the beat is drawn finished. */
    enter(index, then) {
      const beat = this.scene.beats[index];
      const answer = () => {
        this.paint(this.stateAt(index));
        then?.();
      };
      this.describe(index);
      if (!beat.keys && !beat.click) {
        this.release();
        return answer();
      }
      this.paint(this.stateAt(index - 1));
      if (beat.keys) this.reach(beat.keys); else this.point(beat.click);
      this.later(() => {
        this.shadowRoot.querySelectorAll('.keycap, .pointer.on').forEach(node => node.classList.add('down'));
        answer();
        if (!beat.held) this.later(() => this.release(), 650);
      }, 450);
    }

    /* Brings up keycaps, keeping any already held down. */
    reach(keys) {
      const box = this.$('.keys');
      const held = box.classList.contains('on') && box.pressed.every((key, i) => key === keys[i]) ? box.pressed.length : 0;
      if (!held) box.replaceChildren();
      for (const key of keys.slice(held)) {
        const word = WORDS[key];
        const cap = Object.assign(document.createElement('div'), { className: `keycap ${word ? 'worded' : ''}` });
        cap.innerHTML = word ? `<b>${key}</b><small>${word}</small>` : esc(key);
        box.append(cap);
      }
      box.pressed = keys.slice();
      box.classList.add('on');
    }

    /* Puts the pointer on what a click is for. */
    point(target) {
      const spot = this.$(target === 'dock' ? '.dock' : '.plus').getBoundingClientRect();
      const stage = this.$('.stage').getBoundingClientRect();
      const k = stage.width / this.size.w;
      const pointer = this.$('.pointer');
      pointer.style.left = `${(spot.left + spot.width / 2 - stage.left) / k}px`;
      pointer.style.top = `${(spot.top + spot.height / 2 - stage.top) / k}px`;
      pointer.classList.add('on');
      this.$('.scaled').classList.toggle('near', target !== 'dock');
    }

    release() {
      this.$('.keys').classList.remove('on');
      this.$('.pointer').classList.remove('on', 'down');
      this.$('.scaled').classList.remove('near');
    }

    /* ── Playing ── */
    later(run, wait) { (this.timers ||= new Set()).add(setTimeout(run, wait)); }

    setRunning(on) {
      this.running = on;
      this.root.classList.toggle('playing', on);
      const button = this.$('.toggle-play');
      button.innerHTML = on ? ICONS.pause : ICONS.play;
      button.setAttribute('aria-label', on ? 'Pause the animation' : 'Play the animation');
    }

    /* Stopped partway through a beat, a scene settles on that beat finished. */
    halt() {
      this.timers?.forEach(clearTimeout);
      this.timers?.clear();
      if (this.running) this.setRunning(false);
      this.show(this.index);
    }

    play() {
      if (this.running) return;
      this.setRunning(true);
      this.step(this.next ?? 0);
    }

    step(index) {
      const beat = this.scene.beats[index];
      const rest = () => this.later(() => this.step(this.next), beat.hold || Math.max(2300, beat.say.length * 48));
      if (!beat.type) return this.enter(index, rest);
      const write = count => {
        const typed = beat.type.slice(0, count);
        this.paint({ ...this.stateAt(index), search: typed });
        if (count) {
          this.reach([...typed.toUpperCase()]);
          this.shadowRoot.querySelectorAll('.keycap').forEach(cap => cap.classList.add('down'));
        }
        if (count < beat.type.length) return this.later(() => write(count + 1), count ? 190 : 1200);
        this.later(() => this.release(), 700);
        rest();
      };
      this.enter(index, () => write(0));
    }

    /* ── Drawing the state ── */
    draw() {
      const s = this.state;
      const scaled = this.$('.scaled');
      scaled.classList.toggle('unpinned', !s.pinned);
      scaled.classList.toggle('cmd', !!s.cmd);
      scaled.classList.toggle('quit', !!s.quit);
      scaled.style.setProperty('--size', `${s.size || 15}px`);
      scaled.style.setProperty('--grow', (s.size || 15) / 15);

      this.fill('.tabs', s.tabs.map((t, i) => `<div class="tab ${t.color || ''} ${i === s.sel ? 'sel' : ''}"><i class="dot ${t.color || ''}"></i>
        <div class="t"><span class="name">${esc([t.lead, t.title].filter(Boolean).join(' '))}</span><span class="key">⌘${i + 1}</span></div><div class="s">${esc(t.sub)}</div></div>`).join('')
        + `<div class="new">${ICONS.plus}<span class="name">New tab</span><span class="key">⌘T</span></div>`);
      this.fill('.rail', s.tabs.map((t, i) => `<i class="${t.color || ''} ${i === s.sel ? 'sel' : ''}"><span><b>⌘</b>${i + 1}</span></i>`).join(''));
      this.fill('.left ul', s.tabs.map(t => `<li><i class="dot ${t.color || ''}"></i><span>bridge-${t.id}</span><span>${esc(t.title)}</span><span>${t.color || ''}</span></li>`).join(''));

      this.terminal(s.tabs[s.sel]);

      const toast = this.$('.toast');
      if (s.toast != null) this.fill('.toast', `<kbd>⌘${s.toast + 1}</kbd>${esc(s.tabs[s.toast].title)}${s.tabs[s.toast].panes.length > 1 ? `<span class="count">${(s.tabs[s.toast].focus || 0) + 1} of ${s.tabs[s.toast].panes.length}</span>` : ''}`);
      toast.classList.toggle('on', s.toast != null);

      const find = s.search != null;
      if (find) this.fill('.find', this.search(s));
      this.$('.find').classList.toggle('on', find);

      if (s.settings) this.fill('.settings', this.settings(s));
      this.$('.settings').classList.toggle('on', !!s.settings);

      const expose = s.expose != null;
      if (expose) this.fill('.expose', this.pictures(s));
      this.$('.expose').classList.toggle('on', expose);
    }

    /* Only what changed is replaced, so a pulsing dot keeps its rhythm. */
    fill(selector, html) {
      const node = this.$(selector);
      if (node.drawn === html) return;
      node.drawn = html;
      node.innerHTML = html;
    }

    terminal(tab) {
      const box = this.$('.panes');
      const same = box.tab === tab.id && box.children.length === tab.panes.length;
      box.tab = tab.id;
      while (box.children.length > tab.panes.length) box.lastChild.remove();
      while (box.children.length < tab.panes.length) box.append(Object.assign(document.createElement('div'), { className: 'pane' }));
      tab.panes.forEach((lines, p) => {
        const pane = box.children[p];
        pane.classList.toggle('active', tab.panes.length > 1 && p === (tab.focus || 0));
        while (pane.children.length > lines.length) pane.lastChild.remove();
        let wait = 0;
        lines.forEach((line, i) => {
          let node = pane.children[i];
          if (node && node.drawn === line && same) return;
          if (!node) pane.append(node = document.createElement('div'));
          node.drawn = line;
          node.innerHTML = line;
          // Lines a session prints come one after another; a tab you switch to is already there.
          node.className = same ? 'line fresh' : 'line';
          if (same) node.style.setProperty('--wait', `${90 * wait++}ms`);
        });
        [...pane.children].forEach((node, i) => node.classList.toggle('cursor', p === (tab.focus || 0) && i === lines.length - 1 && !tab.color));
      });
    }

    search(s) {
      const { list, pages, chosen } = find(s, s.search);
      const row = (r, i) => `<div class="hit ${i === chosen ? 'on' : ''}">${r.icon ? ICONS[r.icon] : `<i class="dot ${r.color || ''}"></i>`}<div><b>${esc(r.title)}</b><small>${esc(r.detail)}</small></div><em>${r.key || ''}</em></div>`;
      return `<div class="field">${s.search ? esc(s.search) : ''}<i class="caret"></i>${s.search ? '' : '<span class="hint">Search tabs, directories, pages, and commands</span>'}</div>
        <div class="rows">${list.map(row).join('')}${pages.length && list.length ? '<hr>' : ''}${pages.map(p => row(p, -1)).join('')}</div>`;
    }

    pictures(s) {
      const card = this.size.card, full = this.size.h - 16;
      const rows = Math.ceil(s.tabs.length / 2);
      const height = (this.size.h - 104) / rows - 60;
      const k = height / full;
      return `<div class="filter">Filter tabs</div><div class="pics" style="--w:${card * k}px;--h:${height}px;grid-template-columns:repeat(2,${card * k}px)">${s.tabs.map((t, i) => `<div class="pic ${i === s.expose ? 'on' : ''}">
        <div class="shot"><div class="panes" style="width:${card}px;height:${full}px;transform:scale(${k})">${t.panes.map(p => `<div class="pane">${p.map(l => `<div class="line">${l}</div>`).join('')}</div>`).join('')}</div></div>
        <div class="cap"><i class="dot ${t.color || ''}"></i><div><b>${esc([t.lead, t.title].filter(Boolean).join(' '))}</b><small>${esc(t.sub)}</small></div><em>⌘${i + 1}</em></div></div>`).join('')}</div>`;
    }

    settings(s) {
      const font = s.size === 15 ? 'Default' : `font "JetBrainsMono-Regular" ligatures=true size=${s.size}`;
      const row = (label, control, source, extra = '') => `<div class="set"><span>${label}</span>${control}${extra}<code>${esc(source)}</code></div>`;
      const controls = [
        [`<div class="ctl">JetBrains Mono <i>${ICONS.chevron}</i></div>`, font],
        [`<div class="ctl"><i>−</i> ${s.size} pt <i class="plus">+</i></div>`, font],
        ['<div class="toggle lit"></div>', font],
        ['<span style="color:#f8f8f2">120%</span>', 'Default', '<div class="slide"><i></i></div>'],
        ['<div class="ctl"><i>−</i> 6% <i class="plus">+</i></div>', 'Default'],
        ['<div class="toggle"></div>', 'Default'],
        ['<div class="ctl" style="font:15px ui-monospace,Menlo,monospace">code --goto</div>', 'Default'],
      ];
      return `<h4>Settings ${ICONS.close}</h4><div class="search"><i class="caret"></i><span class="hint">Filter settings</span></div>
        ${SCENES.settings.names.map((name, i) => row(name, ...controls[i])).join('')}
        <div class="edit"><b>Edit config.kdl</b></div>`;
    }
  }

  /* One mark for each setting. Bridge's are counted from the card drawn above; iTerm2's from
     iTermAdvancedSettingsModel.m at the version named, less the three its release build leaves out. */
  const ITERM = { version: '3.7.10', advanced: 515 };
  class BridgeSettingsCount extends HTMLElement {
    connectedCallback() {
      if (this.shadowRoot) return;
      const ours = SCENES.settings.names.length;
      const row = (name, count, color) => `<dt>${name}</dt><dd><span>${count}</span><div aria-hidden="true" style="--mark:var(${color})">${'<i></i>'.repeat(count)}</div></dd>`;
      this.attachShadow({ mode: 'open' }).innerHTML = `<style>
        :host { display: block; margin: 1.25em 0 1.5em; color: var(--color-text); }
        dl { margin: 0; } dt { font-weight: 600; } dd { margin: .3em 0 1.2em; display: grid; grid-template-columns: 2.6em 1fr; align-items: start; }
        span { font-variant-numeric: tabular-nums; line-height: 1; } div { display: flex; flex-wrap: wrap; gap: 4px; padding-top: 4px; }
        i { width: 7px; height: 7px; border-radius: 2px; background: var(--mark); }
      </style><dl>${row(`iTerm2 ${ITERM.version}, Advanced pane alone`, ITERM.advanced, '--form-element-border-color')}${row('Bridge, everything', ours, '--theme-color')}</dl>`;
    }
  }

  customElements.define('bridge-settings-count', BridgeSettingsCount);
  customElements.define('bridge-demo', BridgeDemo);
})();
