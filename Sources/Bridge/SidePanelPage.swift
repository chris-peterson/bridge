/// The side panel's page. Each event's detail is drawn as the wire it travelled: down from the
/// session that announced it, through the event and its body, out to each plugin that listens,
/// solid where the plugin replied and dashed where it stayed silent.
enum SidePanelPage {
    static let html = #"""
<!doctype html>
<html>
<head>
<meta charset="utf-8">
<style>
:root {
  --ground: #1e1f29;
  --wash: rgba(255,255,255,.065);
  --hover: rgba(255,255,255,.035);
  --well: rgba(0,0,0,.18);
  --hair: rgba(255,255,255,.07);
  --text: #f8f8f2;
  --text2: #a9adc1;
  --text3: #6f7390;
  --idle: #8b8fa0;
  --working: #ffb86c;
  --blocked: #ff5555;
  --j-key: #8f9bd0;
  --j-str: #e9f0a0;
  --j-num: #bd93f9;
  --j-lit: #ff79c6;
  --zoom: #4f8bff;
  --late: #ffb86c;
  --copied: #50fa7b;
  --mono: "SF Mono", ui-monospace, Menlo, monospace;
  --sans: -apple-system, "SF Pro Text", system-ui, sans-serif;
}
* { box-sizing: border-box; }
html, body {
  margin: 0; height: 100%; overflow: hidden;
  background: var(--ground); color: var(--text);
  font: 13px/1.45 var(--sans);
  -webkit-font-smoothing: antialiased;
  -webkit-user-select: none; cursor: default;
}
button { font: inherit; color: inherit; background: none; border: 0; padding: 0; cursor: default; }
:focus-visible { outline: 2px solid rgba(139,233,253,.55); outline-offset: 1px; border-radius: 6px; }
.mono { font-family: var(--mono); }

/* Copy: an icon beside a value worth pasting elsewhere; a green check for a moment once it has. */
.copyable { display: inline-flex; align-items: center; gap: 4px; max-width: 100%; }
.copyable > :first-child { min-width: 0; word-break: break-all; }
.copy {
  flex: none; width: 20px; height: 18px; border-radius: 5px; color: var(--text3);
  display: inline-grid; place-items: center; opacity: .55;
}
.copy svg { width: 13px; height: 13px; }
.copyable:hover .copy, .copy:focus-visible { opacity: 1; }
.copy:hover { color: var(--text); background: var(--hover); }
.copy.done, .copy.done:hover { color: var(--copied); background: none; opacity: 1; }
.copy.done svg { animation: copied .18s ease-out; }
@keyframes copied { from { transform: scale(.6); } }
@media (prefers-reduced-motion: reduce) { .copy.done svg { animation: none; } }

/* A path that opens in Finder: a folder in the margin before it, so showing it moves nothing. */
.reveal { position: relative; text-align: left; }
.reveal svg { position: absolute; left: -17px; top: calc(50% - 6.5px); width: 13px; height: 13px; color: var(--text2); opacity: 0; }
.reveal:hover svg, .reveal:focus-visible svg, body.command .reveal svg { opacity: 1; }
.reveal:hover { text-decoration: underline; text-underline-offset: 3px; }

/* Header: level with the traffic lights. */
header {
  height: 30px; margin-top: 3px; padding: 0 10px 0 16px;
  display: flex; align-items: center; gap: 6px;
}
header h1 { font-size: 13px; font-weight: 600; margin: 0; color: var(--text2); letter-spacing: .01em; }
header .grow { flex: 1; }
.icon {
  width: 26px; height: 22px; border-radius: 6px; color: var(--text3);
  display: inline-grid; place-items: center;
}
.icon:hover { color: var(--text); background: var(--hover); }
#back { display: none; align-items: center; gap: 2px; color: var(--text2); font-size: 13px; padding: 2px 8px 2px 2px; border-radius: 6px; margin-left: -6px; }
#back:hover { color: var(--text); background: var(--hover); }
/* The ×, lit like the pinned sidebar's, and the page's key beside it while ⌘ is held, as the
   sidebar's shows its own. */
#close { color: var(--text); }
#close-key { display: none; font-size: 12px; font-weight: 500; color: var(--text2); }
body.command #close-key { display: inline; }
body.detail #back { display: inline-flex; }
body.detail header h1 { display: none; }

.view { position: absolute; top: 36px; left: 0; right: 0; bottom: 0; overflow-y: auto; display: none; }
body.page-session:not(.detail) #session, body.page-session.detail #detail, body.page-settings #settings, body.page-calendar #calendar { display: block; }
.view::-webkit-scrollbar { width: 8px; }
.view::-webkit-scrollbar-thumb { background: rgba(255,255,255,.08); border-radius: 4px; }

/* Stream */
.filter-wrap { padding: 4px 10px 6px; position: sticky; top: 0; background: var(--ground); z-index: 1; }
.filter {
  width: 100%; height: 28px; border-radius: 7px; border: 0; outline: 0;
  background: rgba(255,255,255,.045); color: var(--text); padding: 0 10px;
  font: 12.5px var(--sans); -webkit-user-select: text;
}
.filter::placeholder { color: var(--text3); }
.filter:focus { background: rgba(255,255,255,.07); }
.facts label { align-self: center; }
.facts .v:has(> input) { align-self: center; margin: -3px 0; }
input.tabtext {
  width: 100%; box-sizing: border-box;
  height: 28px; border-radius: 7px; border: 0; outline: 0; min-width: 0;
  background: rgba(255,255,255,.045); color: var(--text); padding: 0 10px;
  font: 13px var(--sans); -webkit-user-select: text;
}
input.tabtext::placeholder { color: var(--text3); }
input.tabtext:focus { background: rgba(255,255,255,.08); box-shadow: 0 0 0 1px rgba(255,255,255,.12); }
input.command {
  width: 190px; box-sizing: border-box; height: 26px; border-radius: 7px; border: 0; outline: 0;
  background: rgba(255,255,255,.07); color: var(--text); padding: 0 9px;
  font: 12px var(--mono); -webkit-user-select: text;
}
input.command:focus { box-shadow: 0 0 0 1px rgba(255,255,255,.2); }
input.command:disabled { opacity: .4; }
.day { color: var(--text3); font-size: 11.5px; padding: 12px 18px 4px; }
.ev {
  display: block; width: calc(100% - 16px); margin: 0 8px; text-align: left;
  padding: 8px 10px 9px; border-radius: 8px;
}
.ev:hover { background: var(--hover); }
.ev.fresh { animation: arrive 1.6s ease-out; }
@keyframes arrive { from { background: rgba(255,255,255,.11); } to { background: transparent; } }
.row1 { display: flex; align-items: baseline; gap: 8px; }
.key { font: 12.5px/1.4 var(--mono); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; flex: 1; }
.key .pub { color: var(--hue); }
.key .sep { color: var(--text3); }
time { color: var(--text3); font-size: 11.5px; font-variant-numeric: tabular-nums; flex: none; }
.origin { display: flex; align-items: center; gap: 6px; margin-top: 2px; font-size: 12px; color: var(--text2); white-space: nowrap; overflow: hidden; }
.origin .task { color: var(--text3); overflow: hidden; text-overflow: ellipsis; }
.dot { width: 6px; height: 6px; border-radius: 50%; flex: none; background: var(--dot, var(--idle)); }
.body {
  margin-top: 5px; font: 11.5px/1.5 var(--mono); color: var(--text3);
  display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden; overflow-wrap: anywhere;
}
.replies { margin-top: 5px; font-size: 11.5px; color: var(--text3); display: flex; gap: 10px; flex-wrap: wrap; }
.replies span { display: inline-flex; align-items: center; gap: 5px; }
.replies .who { color: var(--hue); }
.replies .failed { color: var(--blocked); }
.j-key { color: var(--j-key); }
.j-str { color: var(--j-str); }
.j-num { color: var(--j-num); }
.j-lit { color: var(--j-lit); }
.j-p { color: var(--text3); }
.empty { color: var(--text3); padding: 28px 22px; font-size: 12.5px; max-width: 32em; }
.empty strong { color: var(--text2); font-weight: 500; display: block; margin-bottom: 4px; }

/* Detail */
#detail { padding: 6px 18px 40px; -webkit-user-select: text; cursor: auto; }
.title { font: 600 16px/1.35 var(--mono); margin: 4px 0 2px; word-break: break-all; }
.title .pub { color: var(--hue); }
.title .sep { color: var(--text3); font-weight: 400; }
.fullkey { font: 11px var(--mono); color: var(--text3); -webkit-user-select: text; cursor: text; }
.when { color: var(--text2); font-size: 12.5px; margin: 10px 0 4px; max-width: 34em; }
.stamp { color: var(--text3); font-size: 11.5px; }

.wire { position: relative; margin-top: 18px; padding-left: 22px; }
.wire::before {
  content: ""; position: absolute; left: 6px; top: 10px; bottom: var(--tail, 14px);
  width: 1.5px; background: rgba(255,255,255,.22);
}
.node { position: relative; padding-bottom: 18px; }
.node::before {
  content: ""; position: absolute; left: -21px; top: 5px; width: 11px; height: 11px; border-radius: 50%;
  background: var(--ground); border: 1.5px solid var(--ring, var(--text3));
}
.node.event::before { background: var(--hue); border-color: var(--hue); }
.node .head { display: flex; align-items: baseline; gap: 8px; }
.node .name { font-weight: 600; font-size: 13px; }
.node .name.mono { font-family: var(--mono); font-weight: 500; font-size: 12.5px; }
.node .meta { color: var(--text3); font-size: 11.5px; }
.node .sub { color: var(--text2); font-size: 12px; margin-top: 1px; }
.node .grow { flex: 1; }
.pill {
  font-size: 11.5px; color: var(--text2); border-radius: 6px; padding: 2px 8px;
  background: rgba(255,255,255,.055); white-space: nowrap;
}
.pill:hover { background: rgba(255,255,255,.1); color: var(--text); }
pre.well {
  margin: 8px 0 0; padding: 8px 10px; border-radius: 7px; background: var(--well);
  font: 11.5px/1.55 var(--mono); color: var(--text2); white-space: pre-wrap; word-break: break-word;
  max-height: 11.5em; overflow: hidden; position: relative;
}
pre.well.open { max-height: none; }
pre.well.clipped:not(.open)::after {
  content: "Show all"; position: absolute; right: 0; bottom: 0; left: 0; padding: 18px 10px 6px; text-align: right;
  font: 11.5px var(--sans); color: var(--text2); background: linear-gradient(transparent, #1a1b24 60%);
}
.fields { margin-top: 8px; display: grid; grid-template-columns: max-content 1fr; column-gap: 12px; row-gap: 7px; font-size: 12px; }
.fields .f { font-family: var(--mono); color: var(--j-key); font-size: 11.5px; padding-top: 1px; }
.fields .v { font-family: var(--mono); font-size: 11.5px; word-break: break-all; }
.fields .d { color: var(--text3); font-family: var(--sans); font-size: 11.5px; margin-top: 1px; word-break: normal; }
.fields a { color: var(--j-str); text-decoration: none; }
.fields a:hover { text-decoration: underline; }
.listener.silent::before { border-style: dashed; }
.listener .name { color: var(--hue); }
.listener .why { color: var(--text3); font-size: 11.5px; margin-top: 3px; max-width: 34em; }
.listener .failed { color: var(--blocked); }
.listeners-note { color: var(--text3); font-size: 11.5px; margin: -6px 0 14px; }

/* Settings */
#settings-body { padding: 4px 18px 40px; }
.setting { display: grid; grid-template-columns: 1fr auto; gap: 2px 12px; padding: 10px 0; border-bottom: 1px solid var(--hair); }
.setting .label { color: var(--text2); }
.setting .value { color: var(--text); text-align: right; }
.setting .control { display: flex; align-items: center; justify-content: flex-end; }

/* A switch: the knob slides right and the track lights when on. */
.switch { width: 30px; height: 18px; border-radius: 9px; background: rgba(255,255,255,.14); position: relative; transition: background .15s; }
.switch::after { content: ""; position: absolute; top: 2px; left: 2px; width: 14px; height: 14px; border-radius: 50%; background: #d7d9e4; transition: transform .15s; }
.switch[aria-checked="true"] { background: #6c8cff; }
.switch[aria-checked="true"]::after { transform: translateX(12px); background: #fff; }
.switch:disabled, .stepper button:disabled, .choice:disabled { opacity: .4; }

.stepper { display: inline-flex; align-items: center; border-radius: 7px; background: rgba(255,255,255,.06); }
.stepper button { width: 24px; height: 22px; border-radius: 7px; color: var(--text2); font-size: 14px; line-height: 1; }
.stepper button:not(:disabled):hover { color: var(--text); background: var(--hover); }
.stepper output { min-width: 4.2em; text-align: center; font-variant-numeric: tabular-nums; color: var(--text); font-size: 12.5px; }

/* A slider that stops at notches: the rail's dots are its stops, lit up to the thumb, and the
   larger dot is 100%, the terminal's own size. The labels sit under the stops they name. */
.setting.wide .value { font-variant-numeric: tabular-nums; }
.setting.wide .control { grid-column: 1 / -1; display: block; padding: 6px 0 2px; }
.notched { --thumb: 16px; position: relative; }
.notched .rail { position: absolute; left: calc(var(--thumb) / 2); right: calc(var(--thumb) / 2); top: 8px; height: 0; pointer-events: none; }
.notched .rail::before, .notched .rail::after { content: ""; position: absolute; left: 0; top: -1.5px; height: 3px; border-radius: 2px; }
.notched .rail::before { right: 0; background: rgba(255,255,255,.1); }
.notched .rail::after { width: calc(var(--p) * 100%); background: #6c8cff; }
.notched .rail i {
  position: absolute; left: calc(var(--at) * 100%); top: 0; width: 5px; height: 5px; margin: -2.5px 0 0 -2.5px;
  border-radius: 50%; background: #3a3c4c; z-index: 1;
}
.notched .rail i.home { width: 8px; height: 8px; margin: -4px 0 0 -4px; background: #4b4e63; }
.notched .rail i.lit { background: #9fb3ff; }
.notched input {
  -webkit-appearance: none; appearance: none; display: block; width: 100%; height: var(--thumb); margin: 0;
  background: transparent; position: relative; z-index: 2;
}
.notched input:focus { outline: none; }
.notched input::-webkit-slider-runnable-track { height: var(--thumb); background: transparent; }
.notched input::-webkit-slider-thumb {
  -webkit-appearance: none; width: var(--thumb); height: var(--thumb); border-radius: 50%;
  background: #f4f5fa; box-shadow: 0 0 0 4px var(--ground), 0 1px 3px rgba(0,0,0,.5);
}
.notched input:active::-webkit-slider-thumb { background: #fff; }
.notched input:focus-visible::-webkit-slider-thumb { box-shadow: 0 0 0 3px var(--ground), 0 0 0 5px #6c8cff; }
.notched input:disabled { opacity: .4; }
.notched .marks { position: relative; height: 15px; margin: 5px calc(var(--thumb) / 2) 0; font-size: 11px; color: var(--text3); font-variant-numeric: tabular-nums; }
.notched .marks span { position: absolute; left: calc(var(--at) * 100%); transform: translateX(-50%); }
.notched .marks span:first-child { transform: translateX(calc(var(--thumb) / -2)); }
.notched .marks span:last-child { transform: translateX(calc(-100% + var(--thumb) / 2)); }
.notched .marks span.on { color: var(--text2); }

/* The fonts, one row each: a radio, the name with who made it, why it's offered, and its facts. */
.fontlist { display: grid; gap: 2px; margin: 0 -10px; }
.font {
  display: grid; grid-template-columns: 16px 1fr; column-gap: 10px; align-items: baseline; text-align: left; width: 100%;
  padding: 8px 10px; border-radius: 8px; color: var(--text2);
}
.font:not(:disabled):hover { background: var(--hover); }
.font[aria-checked="true"] { background: var(--wash); }
.font .radio { width: 12px; height: 12px; border-radius: 50%; border: 1.5px solid var(--text3); align-self: center; grid-row: 1; }
.font[aria-checked="true"] .radio { border: 3.5px solid #6c8cff; background: #fff; }
.font .head { display: flex; align-items: baseline; gap: 8px; grid-column: 2; min-width: 0; }
.font .name { color: var(--text); font-weight: 600; }
.font .maker { color: var(--text3); font-size: 11.5px; margin-left: auto; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.font .about { grid-column: 2; display: block; min-width: 0; }
.font .why { display: block; font-size: 12px; margin-top: 2px; line-height: 1.4; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.font .preview { display: block; width: 300px; max-width: 100%; height: auto; margin-top: 7px; border-radius: 7px; }
.font .tags { display: flex; flex-wrap: wrap; gap: 4px; margin-top: 5px; }
.font .tags span { font-size: 11px; padding: 1px 6px; border-radius: 5px; background: rgba(255,255,255,.06); color: var(--text3); }
.font .tags span.lead { color: var(--text2); background: rgba(108,140,255,.16); }
.font:disabled { opacity: .4; }

.choice {
  -webkit-appearance: none; appearance: none; max-width: 190px; font: 12.5px var(--sans); color: var(--text);
  background: rgba(255,255,255,.06) no-repeat right 8px center / 8px 5px;
  background-image: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 8 5'%3E%3Cpath d='M.5.5 4 4 7.5.5' fill='none' stroke='%23a9adc1' stroke-width='1.2'/%3E%3C/svg%3E");
  border: 0; border-radius: 7px; padding: 3px 24px 3px 9px; text-overflow: ellipsis;
}
.choice:hover { background-color: rgba(255,255,255,.1); }
@media (prefers-reduced-motion: reduce) { .switch, .switch::after { transition: none; } }
.setting .source { grid-column: 1 / -1; font: 11px var(--mono); color: var(--text3); }
.note { color: var(--text3); font-size: 12px; margin: 14px 0; max-width: 32em; }
.action {
  font-size: 12.5px; padding: 5px 12px; border-radius: 7px; background: rgba(255,255,255,.08); color: var(--text);
}
.action:hover { background: rgba(255,255,255,.13); }
.path { font: 11px var(--mono); color: var(--text3); margin-top: 10px; word-break: break-all; }
.path:hover { color: var(--text2); }
.problem { margin-top: 14px; padding: 9px 11px; border-radius: 7px; background: rgba(255,85,85,.09); color: #ffb3b3; font-size: 12px; }
.problem .mono { font-size: 11.5px; }

/* Session */
#session { padding: 4px 18px 40px; }
.recent { margin: 18px -18px 0; padding-top: 14px; border-top: 1px solid var(--hair); }
.recent h2 { font-size: 13px; font-weight: 600; color: var(--text2); margin: 0 18px 2px; }
.recent .day { padding-left: 18px; }
.recent .empty { padding: 8px 18px; }
.nowrap { white-space: nowrap; word-break: normal; }
.facts { display: grid; grid-template-columns: max-content 1fr; gap: 7px 14px; margin: 8px 0 4px; }
.facts .k { color: var(--text3); }
.facts .v { color: var(--text); word-break: break-all; -webkit-user-select: text; cursor: text; }
.facts .v.mono { font-size: 12px; }
.facts .v button:not(.copy) { color: var(--text); text-align: left; }
.facts .v button:not(.copy):hover { color: var(--j-str); }
.agent { margin-top: 18px; padding-top: 14px; border-top: 1px solid var(--hair); }
.agent .who { display: flex; align-items: center; gap: 8px; }
.agent .tool { font: 600 11px var(--mono); letter-spacing: .02em; color: var(--tool); }
.agent .project { font-weight: 600; }
.agent .task { color: var(--text2); margin-top: 2px; }
.dot { width: 7px; height: 7px; border-radius: 50%; background: var(--idle); flex: none; }
.dot.working { background: var(--working); } .dot.blocked { background: var(--blocked); }
.rigline { font: 12.5px var(--mono); color: var(--text); }
.chips { display: flex; flex-wrap: wrap; gap: 4px; }
.chip { font: 11px var(--mono); padding: 1px 6px; border-radius: 5px; background: var(--wash); color: var(--text2); }
.chip.out { text-decoration: line-through; color: var(--text3); }

/* Calendar */
#calendar { padding: 0 0 40px; }
.daybar { display: flex; align-items: center; gap: 4px; padding: 2px 10px 8px 16px; position: sticky; top: 0; background: var(--ground); z-index: 1; }
.daybar .label { font-weight: 600; flex: 1; }
.daybar .icon { width: 24px; }
.daybar .pill { margin-left: 4px; }
.mt { display: grid; grid-template-columns: 4.6em 1fr auto; gap: 0 10px; align-items: center; margin: 0 8px; padding: 9px 10px; border-radius: 8px; position: relative; }
.mt .when { margin: 0; font-size: 12px; color: var(--text2); font-variant-numeric: tabular-nums; line-height: 1.35; }
.mt .when small { display: block; color: var(--text3); font-size: 11px; }
.mt .what { min-width: 0; }
.mt .name { font-weight: 600; overflow-wrap: anywhere; }
#calendar.measuring .name { white-space: nowrap; }
.mt .meta { color: var(--text3); font-size: 11.5px; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.mt.now { background: var(--wash); }
.mt.call { animation: call .9s ease-in-out 4 alternate; }
@keyframes call { to { background: rgba(79,139,255,.42); } }
.mt.now::before { content: ""; position: absolute; left: 0; top: 9px; bottom: 9px; width: 2.5px; border-radius: 2px; background: var(--zoom); }
.mt.now .meta.soon, .mt .meta.soon { color: var(--zoom); }
.mt.past .when, .mt.past .what { opacity: .5; }
.mt.declined .name, .mt.canceled .name { text-decoration: line-through; text-decoration-color: var(--text3); color: var(--text2); }
.mt.now.late::before { background: var(--late); }
.mt.late .meta.soon { color: var(--late); }
.mt.allday { grid-template-columns: 4.6em 1fr; }
.clear { color: var(--text3); font-size: 12px; text-align: center; padding: 14px 0; }
.join { font-size: 12px; font-weight: 600; padding: 4px 11px; border-radius: 7px; background: var(--zoom); color: #fff; }
.join:hover { filter: brightness(1.12); }
.join.late { background: var(--late); color: var(--ground); }
.join:focus-visible { outline: 2px solid var(--text); outline-offset: 2px; }

@media (prefers-reduced-motion: reduce) { .ev.fresh { animation: none; } .mt.call { animation: none; background: rgba(79,139,255,.3); } }
</style>
</head>
<body class="page-session">
<header>
  <button id="back">
    <svg width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><path d="M10 3.5 5.5 8l4.5 4.5"/></svg>
    Session
  </button>
  <h1 id="heading">Session</h1>
  <span class="grow"></span>
  <span id="close-key"></span>
  <button class="icon" id="close" aria-label="Close">
    <svg width="12" height="12" viewBox="0 0 12 12" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" pointer-events="none"><path d="M2.5 2.5l7 7M9.5 2.5l-7 7"/></svg>
  </button>
</header>
<main class="view" id="detail"></main>
<main class="view" id="session"></main>
<main class="view" id="calendar"></main>
<main class="view" id="settings">
  <div class="filter-wrap"><input id="settings-filter" class="filter" placeholder="Filter settings" spellcheck="false"></div>
  <div id="settings-body"></div>
</main>
<script>
const post = m => window.webkit.messageHandlers.bridge.postMessage(m);
const COPY_ICON = `<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.4" stroke-linejoin="round" aria-hidden="true"><rect x="5.5" y="5.5" width="8" height="8" rx="1.8"/><path d="M10.5 3.2V3.5A1.5 1.5 0 0 0 9 2H4A1.5 1.5 0 0 0 2.5 3.5V9A1.5 1.5 0 0 0 4 10.5h.3" stroke-linecap="round"/></svg>`;
const CHECK_ICON = `<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M3.2 8.4l3.1 3.1 6.5-7"/></svg>`;
const FOLDER_ICON = `<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.4" stroke-linejoin="round" aria-hidden="true"><path d="M1.8 12.2V4.3a1 1 0 0 1 1-1h3.1l1.6 1.8h5.7a1 1 0 0 1 1 1v6.1a1 1 0 0 1-1 1H2.8a1 1 0 0 1-1-1z"/></svg>`;
/// A path that opens in Finder.
const revealable = (path, cls) =>
  `<button class="reveal ${cls}" data-reveal="${esc(path)}" aria-label="Show ${esc(tilde(path))} in Finder">${FOLDER_ICON}${esc(tilde(path))}</button>`;
/// A value with a copy button after it. `shown` is the value's own markup; `text` is what's copied.
const copyable = (shown, text, what) =>
  `<span class="copyable">${shown}<button class="copy" data-copy="${esc(text)}" aria-label="Copy ${what}">${COPY_ICON}</button></span>`;
const state = { focusName: false, events: [], eventsRead: false, sessions: {}, spec: null, commands: {}, page: "session", open: null, seen: null, settings: null, settingsFilter: "", fontsOpen: false, session: null, calendar: null, calendarAnchor: null, calls: [], callUntil: 0 };
const $ = id => document.getElementById(id);
const esc = s => String(s ?? "").replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));

// Each plugin keeps one hue wherever it appears, as publisher or listener.
const HUES = { anchor: "#8be9fd", tack: "#bd93f9", beacon: "#ff79c6", mate: "#50fa7b", masthead: "#f1fa8c", cleat: "#a4ffff", sextant: "#d6acff", shipyard: "#ffffa5" };
const SPARE = ["#69ff94", "#ff92df", "#8be9fd", "#d6acff", "#f1fa8c", "#a4ffff"];
function hue(plugin) {
  if (!plugin) return "#a9adc1";
  if (HUES[plugin]) return HUES[plugin];
  let h = 0; for (const c of plugin) h = (h * 31 + c.charCodeAt(0)) >>> 0;
  return SPARE[h % SPARE.length];
}

function highlight(json, pretty) {
  let text = json;
  if (pretty) { try { text = JSON.stringify(JSON.parse(json), null, 2); } catch (e) {} }
  const rx = /("(?:[^"\\]|\\.)*")(\s*:)?|(-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)|\b(true|false|null)\b|([{}\[\],:])/g;
  let out = "", last = 0, m;
  while ((m = rx.exec(text))) {
    out += esc(text.slice(last, m.index));
    if (m[1]) out += m[2] ? `<span class="j-key">${esc(m[1])}</span><span class="j-p">${esc(m[2])}</span>` : `<span class="j-str">${esc(m[1])}</span>`;
    else if (m[3]) out += `<span class="j-num">${m[3]}</span>`;
    else if (m[4]) out += `<span class="j-lit">${m[4]}</span>`;
    else out += `<span class="j-p">${esc(m[5])}</span>`;
    last = rx.lastIndex;
  }
  return out + esc(text.slice(last));
}

function valueHTML(v) {
  if (typeof v === "string") {
    if (/^https?:\/\//.test(v)) return `<a href="#" data-url="${esc(v)}">${esc(v)}</a>`;
    return `<span class="j-str">${esc(v)}</span>`;
  }
  if (typeof v === "number") return `<span class="j-num">${v}</span>`;
  if (v === null || typeof v === "boolean") return `<span class="j-lit">${v}</span>`;
  return highlight(JSON.stringify(v), false);
}

function ago(t) {
  const s = Math.max(0, (Date.now() - t) / 1000);
  if (s < 45) return "now";
  if (s < 3600) return Math.round(s / 60) + "m";
  if (s < 86400) return Math.round(s / 3600) + "h";
  return new Date(t).toLocaleDateString(undefined, { weekday: "short" });
}
function day(t) {
  const d = new Date(t), today = new Date();
  const start = x => new Date(x.getFullYear(), x.getMonth(), x.getDate()).getTime();
  const diff = Math.round((start(today) - start(d)) / 86400000);
  if (diff === 0) return "Today";
  if (diff === 1) return "Yesterday";
  return d.toLocaleDateString(undefined, { weekday: "long", month: "short", day: "numeric" });
}
function fullTime(t) {
  return new Date(t).toLocaleString(undefined, { weekday: "short", month: "short", day: "numeric", hour: "numeric", minute: "2-digit", second: "2-digit" });
}

function tilde(path) {
  if (!path) return "";
  const m = path.match(/^\/Users\/[^/]+/);
  return m ? "~" + path.slice(m[0].length) : path;
}
function basename(path) { return (path || "").split("/").filter(Boolean).pop() || ""; }

function origin(ev) {
  const s = state.sessions[ev.sessionID] || {};
  return {
    project: s.project || basename(ev.cwd) || "Session",
    task: s.task || "",
    color: s.color,
    tab: s.tab ? { tab: s.tab, workspace: s.workspace } : null,
  };
}

function specFor(key) { return state.spec?.events?.find(e => e.key === key) || null; }

function hookName(command) {
  const m = (command || "").match(/([\w.-]+\.(?:sh|py|js|ts|rb|mjs))\b/);
  return m ? m[1] : (command || "hook").split(/\s+/)[0];
}

// Who a reply came from: the listener the spec says runs that hook, else the plugin the
// hook's path names, else the name the reply signs itself with.
// What a hook's outcome means, for any but plain success.
const OUTCOMES = { non_blocking_error: "failed", blocking_error: "failed and blocked the call", cancelled: "cancelled", system_message: "warned" };

function handles(sub, command) {
  return (sub.handled_by || "").split(",").map(h => h.trim()).filter(Boolean).some(h => command.includes(h));
}
function responder(r, spec) {
  for (const s of spec?.subscribers || []) if (handles(s, r.command)) return s.subscriber;
  // A hook the spec lists under another event is still that plugin's.
  for (const e of state.spec?.events || []) for (const s of e.subscribers || []) if (handles(s, r.command)) return s.subscriber;
  let m = r.command.match(/plugins\/(?:cache|marketplaces)\/[^/]+\/([^/]+)\//) || r.command.match(/\/src\/[^/]+\/[^/]+\/([^/]+)\//);
  if (m) return m[1];
  m = (r.output || "").match(/^([a-z][a-z0-9-]+): /);
  return m ? m[1] : null;
}

function listenersOf(ev) {
  const spec = specFor(ev.key);
  const map = new Map();
  for (const s of spec?.subscribers || []) map.set(s.subscriber, { name: s.subscriber, reason: s.reason, handledBy: s.handled_by, declared: true, replies: [] });
  for (const r of ev.responses || []) {
    const who = responder(r, spec) || hookName(r.command);
    if (!map.has(who)) map.set(who, { name: who, declared: false, replies: [] });
    map.get(who).replies.push(r);
  }
  return [...map.values()];
}

/// The events the selected tab's agents announced, newest first (SESSION-07).
function tabEvents() {
  const ids = new Set((state.session?.agents || []).map(a => a.sessionID).filter(Boolean));
  return state.events.filter(ev => ids.has(ev.sessionID));
}

/// The selected tab's recent events, at the bottom of the session page, grouped by day.
function recentHTML() {
  let html = `<section class="recent"><h2>Recent events</h2>`;
  const shown = tabEvents();
  if (!state.eventsRead) return html + `<div class="empty">Reading the last day’s transcripts for events…</div></section>`;
  if (!shown.length) return html + `<div class="empty">No events from this tab in the last day. Plugins announce one when something they did lands: a commit pushed, a change request opened, a session started.</div></section>`;
  let lastDay = null;
  for (const ev of shown) {
    const d = day(ev.time);
    if (d !== lastDay) { html += `<div class="day">${esc(d)}</div>`; lastDay = d; }
    const fresh = state.seen && !state.seen.has(ev.id) ? " fresh" : "";
    const replies = listenersOf(ev).filter(l => l.replies.length).map(l => {
      const failed = l.replies.some(r => r.outcome.includes("error"));
      return `<span style="--hue:${hue(l.name)}"><span class="who">${esc(l.name)}</span><span class="${failed ? "failed" : ""}">${failed ? "failed" : "replied"}</span></span>`;
    }).join("");
    html += `<button class="ev${fresh}" data-id="${esc(ev.id)}" style="--hue:${hue(ev.publisher)}">
      <div class="row1"><span class="key"><span class="pub">${esc(ev.publisher)}</span><span class="sep">/</span>${esc(ev.name)}</span><time data-t="${ev.time}">${ago(ev.time)}</time></div>
      ${ev.body && ev.body !== "{}" ? `<div class="body">${highlight(ev.body, false)}</div>` : ""}
      ${replies ? `<div class="replies">${replies}</div>` : ""}
    </button>`;
  }
  return html + `</section>`;
}

function renderDetail() {
  const ev = state.events.find(e => e.id === state.open);
  const el = $("detail");
  if (!ev) { el.innerHTML = `<div class="empty"><strong>This event is no longer listed</strong>Bridge keeps the last day of events.</div>`; return; }
  const spec = specFor(ev.key);
  const o = origin(ev);
  const command = state.commands[ev.id];
  let body = null; try { body = JSON.parse(ev.body); } catch (e) {}
  const described = Object.fromEntries((spec?.fields || []).map(f => [f.name, f]));
  const fieldNames = body && typeof body === "object" ? Object.keys(body) : [];

  const listeners = listenersOf(ev);
  const anySilent = listeners.some(l => !l.replies.length);

  let html = `
    <div class="title" style="--hue:${hue(ev.publisher)}"><span class="pub">${esc(ev.publisher)}</span><span class="sep">/</span>${esc(ev.name)}</div>
    ${copyable(`<span class="fullkey">${esc(ev.key)}</span>`, ev.key, "key")}
    ${spec?.when ? `<p class="when">When ${esc(spec.when)}</p>` : ""}
    <div class="stamp">${esc(fullTime(ev.time))}</div>
    <div class="wire">`;

  // The session that announced it.
  html += `<div class="node" style="--ring:var(--${o.color || "idle"})">
      <div class="head"><span class="name">${esc(o.project)}</span><span class="grow"></span>
        ${o.tab ? `<button class="pill" data-session="${esc(ev.sessionID)}">Go to tab</button>` : `<button class="pill" data-reveal="${esc(ev.transcript)}">Show transcript</button>`}</div>
      ${o.task ? `<div class="sub">${esc(o.task)}</div>` : ""}
      <div class="meta">${esc([ev.branch, tilde(ev.cwd)].filter(Boolean).join("  "))}${ev.subagent ? "  (subagent)" : ""}</div>
      ${o.tab ? `<div class="meta">Tab “${esc(o.tab.tab)}”${o.tab.workspace ? ` in ${esc(o.tab.workspace)}` : ""}</div>` : `<div class="meta">Not open in Bridge</div>`}
      ${command === undefined ? "" : command ? `<pre class="well">${esc(command)}</pre>` : ""}
    </div>`;

  // The event and what it carried.
  html += `<div class="node event" style="--hue:${hue(ev.publisher)}">
      <div class="head"><span class="name mono">${esc(ev.name)}</span><span class="meta">from ${esc(ev.publisher)}${spec?.emitted_by ? `, ${esc(spec.emitted_by)}` : ""}</span></div>`;
  if (fieldNames.length) {
    html += `<div class="fields">` + fieldNames.map(n => `
        <div class="f">${esc(n)}</div>
        <div class="v">${valueHTML(body[n])}${described[n]?.describe ? `<div class="d">${esc(described[n].describe)}</div>` : ""}</div>`).join("") + `</div>`;
  } else if (!body) {
    html += `<pre class="well">${highlight(ev.body, false)}</pre>`;
  } else {
    html += `<div class="meta">No body</div>`;
  }
  html += `</div>`;

  // Who listens, and what each said back.
  if (!listeners.length) {
    html += `<div class="node" style="--ring:var(--text3)"><div class="sub">${state.spec ? "No plugin listens for this event." : "Bridge couldn’t load the events spec, so it can’t say who listens."}</div></div>`;
  }
  for (const l of listeners) {
    const silent = !l.replies.length;
    html += `<div class="node listener${silent ? " silent" : ""}" style="--hue:${hue(l.name)};--ring:${hue(l.name)}">
      <div class="head"><span class="name">${esc(l.name)}</span><span class="meta">${silent ? "no reply recorded" : l.replies.map(r => `${esc(hookName(r.command))}${OUTCOMES[r.outcome] ? `, <span class="failed">${OUTCOMES[r.outcome]}</span>` : ""}${r.exitCode != null && r.exitCode !== 0 ? `, exit ${r.exitCode}` : ""}${r.durationMs != null ? `, ${r.durationMs} ms` : ""}`).join("; ")}</span></div>
      ${l.replies.filter(r => r.output).map(r => `${r.sessionID && r.sessionID !== ev.sessionID ? `<div class="meta">in ${esc(origin({ sessionID: r.sessionID }).project)}</div>` : ""}<pre class="well">${esc(r.output)}</pre>`).join("")}
      ${l.reason ? `<div class="why">${esc(l.reason.charAt(0).toUpperCase() + l.reason.slice(1))}</div>` : l.declared ? "" : `<div class="why">Not a listener the spec names.</div>`}
    </div>`;
  }
  html += `</div>`;
  if (anySilent) html += `<p class="listeners-note">A plugin that acts without printing anything leaves no reply, so a dashed line can mean it acted quietly, or isn’t installed in that session.</p>`;
  el.innerHTML = html;
  el.querySelectorAll("pre.well").forEach(p => { if (p.scrollHeight > p.clientHeight + 2) p.classList.add("clipped"); });
}

function render() {
  document.body.className = `page-${state.page}${state.open && state.page === "session" ? " detail" : ""}${state.command ? " command" : ""}`;
  const key = { session: "I", calendar: "J", settings: "," }[state.page] || "";
  document.getElementById("close-key").textContent = key ? `⌘${key}` : "";
  $("heading").textContent = { settings: "Settings", session: "Session", calendar: "Calendar" }[state.page] || "Session";
  if (state.page === "session") { state.open ? renderDetail() : renderSession(); }
  if (state.page === "calendar") renderCalendar();
}

function open(id) {
  state.open = id;
  if (!(id in state.commands)) post({ type: "command", id });
  $("detail").scrollTop = 0;
  render();
}
function back() {
  const id = state.open;
  state.open = null;
  render();
  const row = document.querySelector(`.ev[data-id="${CSS.escape(id || "")}"]`);
  if (row) { row.scrollIntoView({ block: "nearest" }); row.focus({ preventScroll: true }); }
}

window.bridge = {
  commandHeld(held) { state.command = held; document.body.classList.toggle("command", held); },
  page(p) { state.page = p; state.open = null; state.fontsOpen = false; state.calendarAnchor = null; render(); if (p === "calendar") fitCalendar(); },
  events(list) {
    state.eventsRead = true;
    if (state.seen === null && list.length === 0) { state.events = list; render(); return; }
    const before = state.seen;
    state.events = list;
    render();
    state.seen = new Set(list.map(e => e.id));
    if (before === null) document.querySelectorAll(".ev.fresh").forEach(e => e.classList.remove("fresh"));
  },
  sessions(map) { Object.assign(state.sessions, map); render(); },
  spec(spec) { state.spec = spec; render(); },
  command({ id, command }) { state.commands[id] = command; if (state.open === id) renderDetail(); },
  settings(s) { state.settings = s; renderSettings(); },
  session(s) { state.session = s; if (state.page === "session" && !state.open) renderSession(); },
  calendar(c) { state.calendar = c; renderCalendar(); fitCalendar(); },
  // Meetings that started without the user: their rows light up for a few seconds.
  callToMeetings(ids) { state.calls = ids; state.callUntil = Date.now() + 6000; renderCalendar(); },
  /// The session page's name field takes the keyboard, its text selected, once it shows the tab.
  focusName() { state.focusName = true; if (state.session) renderSession(); },
  /// The page's filter, when it has one showing, takes the keyboard.
  focusFilter() {
    const field = state.page === "settings" ? $("settings-filter") : null;
    if (field) { field.focus(); field.select(); }
  },
  openIndex(n) { const ev = tabEvents()[n]; if (ev) open(ev.id); },
  back,
};

/// Where `v` sits between a control's min and max, from 0 to 1.
const along = (c, v) => (v - c.min) / (c.max - c.min);
const percent = v => `${Math.round(v * 100)}%`;

/// A slider's notches, one per step, lit up to `v`; 1 is the terminal's own size.
function notches(c, v) {
  const stops = Math.round((c.max - c.min) / c.step);
  let html = "";
  for (let i = 0; i <= stops; i++) {
    const at = Math.round((c.min + i * c.step) * 100) / 100;
    html += `<i style="--at:${i / stops}" class="${at === 1 ? "home" : ""}${at <= v + 1e-9 ? " lit" : ""}"></i>`;
  }
  return html;
}

/// A setting's control: a switch, a menu of choices, a line of text, a number stepped by its step (1 without
/// one), or a number slid along notches a step apart.
function control(c, shown, off) {
  const dis = off ? " disabled" : "";
  const key = esc(c.key);
  if (c.kind === "toggle")
    return `<button class="switch" role="switch" aria-checked="${c.value}" data-set="${key}"${dis}></button>`;
  if (c.kind === "choice")
    return `<select class="choice" data-set="${key}"${dis}>${c.options.map(o => `<option value="${esc(o.value)}"${o.value === c.value ? " selected" : ""}>${esc(o.label)}</option>`).join("")}</select>`;
  if (c.kind === "text")
    return `<input class="command" type="text" data-set="${key}" value="${esc(c.value)}" spellcheck="false" autocomplete="off"${dis}>`;
  if (c.kind === "stepper")
    return `<span class="stepper"><button data-set="${key}" data-step="-1" aria-label="Smaller"${c.value <= c.min || off ? " disabled" : ""}>−</button><output>${esc(shown)}</output><button data-set="${key}" data-step="1" aria-label="Larger"${c.value >= c.max || off ? " disabled" : ""}>+</button></span>`;
  // The fonts stay folded behind the one in use until the user asks to change it.
  if (c.kind === "fonts" && !state.fontsOpen) {
    const chosen = c.options.find(o => o.value === c.value);
    return `<button class="choice" data-open="fonts" aria-expanded="false"${dis}>${esc(chosen ? chosen.label : shown)}</button>`;
  }
  if (c.kind === "fonts")
    return `<div class="fontlist" role="radiogroup" aria-label="Terminal font">${c.options.map(o => `<button class="font" role="radio" aria-checked="${o.value === c.value}" data-set="${key}" data-value="${esc(o.value)}"${dis}>
        <span class="radio"></span>
        <span class="head"><span class="name">${esc(o.label)}</span>${o.maker ? `<span class="maker">${esc(o.maker)}</span>` : ""}</span>
        <span class="about">
          ${o.detail ? `<span class="why">${esc(o.detail)}</span>` : ""}
          ${o.preview && o.preview.startsWith("data:image/png;base64,") ? `<img class="preview" alt="A sample of terminal text in ${esc(o.label)}" src="${o.preview}">` : ""}
          ${o.tags && o.tags.length ? `<span class="tags">${o.tags.map(t => `<span${t === "Default" ? ` class="lead"` : ""}>${esc(t)}</span>`).join("")}</span>` : ""}
        </span>
      </button>`).join("")}</div>`;
  if (c.kind === "slider") {
    const marks = (c.marks || []).map(m => `<span style="--at:${along(c, m)}"${Math.abs(m - c.value) < 1e-9 ? ` class="on"` : ""}>${percent(m)}</span>`).join("");
    return `<div class="notched" style="--p:${along(c, c.value)}">
      <div class="rail">${notches(c, c.value)}</div>
      <input type="range" data-set="${key}" min="${c.min}" max="${c.max}" step="${c.step || 1}" value="${c.value}" aria-valuetext="${esc(shown)}"${dis}>
      <div class="marks">${marks}</div></div>`;
  }
  return esc(shown);
}
const controlOf = key => (state.settings?.rows || []).map(r => r.control).find(c => c && c.key === key);

function renderSettings() {
  const s = state.settings;
  if (!s) return;
  const words = state.settingsFilter.toLowerCase().split(/\s+/).filter(Boolean);
  const rows = s.rows.filter(r => {
    const hay = [r.label, r.value, r.source || "Default", ...(r.control?.options || []).map(o => o.label)].join(" ").toLowerCase();
    return words.every(w => hay.includes(w));
  });
  // A slider set from the keyboard keeps the keyboard when the page redraws with its new value.
  const focused = document.activeElement?.closest?.("#settings-body") ? document.activeElement.dataset.set : null;
  $("settings-body").innerHTML = `
      ${rows.length ? "" : `<p class="note">No setting matches “${esc(state.settingsFilter)}”.</p>`}
      ${rows.map(r => {
        const wide = r.control?.kind === "slider" || (r.control?.kind === "fonts" && state.fontsOpen);
        const shown = wide ? `<div class="value" data-readout="${esc(r.control.key)}">${esc(r.value)}</div>`
          : r.control ? "" : `<div class="value">${esc(r.value)}</div>`;
        const ctl = r.control ? `<div class="control">${control(r.control, r.value, !!s.error)}</div>` : "";
        return `<div class="setting${wide ? " wide" : ""}"><div class="label">${esc(r.label)}</div>${shown}${ctl}
        <div class="source">${r.source ? esc(r.source) : "Default"}</div></div>`;
      }).join("")}
      <p class="note">Settings live in config.kdl. A change here is written there, leaving the rest of the file as it is; Bridge also applies an edit to the file as soon as you save it.</p>
      <button class="action" data-edit>Edit config.kdl</button>
      <div>${revealable(s.path, "path")}</div>
      ${s.error ? `<div class="problem">config.kdl didn’t read cleanly, so Bridge kept the settings it had.<div class="mono">${esc(s.error)}</div></div>` : ""}`;
  if (focused) document.querySelector(`#settings-body [data-set="${CSS.escape(focused)}"]`)?.focus();
}

const TOOL_COLORS = { claude: "#d97757", codex: "#8b93ff", grok: "#ffffff" };

/// The selected tab and each agent in its panes: what beacon says it's on, and what rig loaded
/// into it, as rig's launch banner names it.
/// The tab's name and subtitle, typed in place: Return keeps the text and gives the keyboard back
/// to the terminal, Escape puts it back as it was, and an empty field returns to the tab's own.
function namesHTML(s) {
  const field = (id, label, key, value, placeholder) => `<label class="k" for="${id}">${label}</label>
    <div class="v"><input class="tabtext" id="${id}" data-field="${key}" data-tab="${esc(s.tabID)}" value="${esc(value)}"
      placeholder="${esc(placeholder)}" spellcheck="false" autocomplete="off"></div>`;
  return field("tab-name", "Tab name", "name", s.name, s.ownTitle)
    + field("tab-subtitle", "Subtitle", "subtitle", s.subtitle, s.ownSubtitle || "None");
}

function commitTabText(input) {
  const s = state.session, tab = input.dataset.tab;
  if (!s || !tab || input.value === input.defaultValue) return;
  input.defaultValue = input.value;
  post({ type: "tabText", tab, field: input.dataset.field, value: input.value });
}

document.addEventListener("keydown", e => {
  const input = e.target.closest?.("input.tabtext");
  if (!input) return;
  if (e.key === "Enter") { e.preventDefault(); commitTabText(input); input.blur(); post({ type: "focusTerminal" }); }
  else if (e.key === "Escape") { e.preventDefault(); e.stopPropagation(); input.value = input.defaultValue; input.blur(); post({ type: "focusTerminal" }); }
}, true);
document.addEventListener("focusout", e => { if (e.target.closest?.("input.tabtext")) commitTabText(e.target); });

function renderSession() {
  const s = state.session;
  if (!s) { $("session").innerHTML = ""; return; }
  // A field being typed in keeps its text and caret while the page follows the tab's beacon state.
  const active = document.activeElement?.closest?.("input.tabtext");
  const typing = active && active.dataset.tab === s.tabID
    ? { field: active.dataset.field, value: active.value, start: active.selectionStart, end: active.selectionEnd } : null;
  const fact = (k, v) => v ? `<div class="k">${k}</div><div class="v">${v}</div>` : "";
  let html = `<div class="facts">
    ${namesHTML(s)}
    ${fact("Workspace", esc(s.workspace))}
    ${fact("zellij", copyable(`<span class="mono">${esc(s.session)}</span>`, s.session, "session name"))}
    ${s.folder ? fact("Folder", copyable(revealable(s.folder, "mono"), s.folder, "path")) : ""}
  </div>`;
  if (!s.agents.length) html += `<p class="note">No agent (Claude Code, Codex, or Grok Build) is running in this tab.</p>`;
  for (const a of s.agents) {
    const r = a.rig;
    html += `<section class="agent" style="--tool:${TOOL_COLORS[a.tool] || "var(--text2)"}">
      <div class="who">${a.status ? `<span class="dot ${esc(a.status)}"></span>` : ""}<span class="tool">${esc(a.tool)}</span>
        ${a.project ? `<span class="project">${esc(a.project)}</span>` : ""}</div>
      ${a.task ? `<div class="task">${esc(a.task)}</div>` : ""}
      <div class="facts">
        ${r ? fact(r.switched ? "Switched to" : "Rigs", `<span class="rigline">${esc(r.label)}</span>`)
            : fact("Rigs", `<span style="color:var(--text3)">Not launched by rig</span>`)}
        ${r && r.pins.length ? fact("Pins", `<div class="chips">${r.pins.map(p => `<span class="chip">${esc(p)}</span>`).join("")}</div>`) : ""}
        ${a.sessionID ? fact("Session", copyable(`<span class="mono nowrap">${esc(a.sessionID)}</span>`, a.sessionID, "session id")) : ""}
        ${fact("Process", copyable(`<span class="mono">${a.pid} · ${esc(a.tty)}</span>`, String(a.pid), "process id"))}
      </div>
      ${r ? r.live.map(p => `<div class="problem">❗ ${esc(p)}: loading the checkout this session runs in or above, so it runs on the files it edits.</div>`).join("") : ""}
    </section>`;
  }
  html += recentHTML();
  $("session").innerHTML = html;
  if (typing) {
    const input = document.querySelector(`input.tabtext[data-field="${typing.field}"]`);
    input.value = typing.value;
    input.focus();
    input.setSelectionRange(typing.start, typing.end);
  } else if (state.focusName) {
    state.focusName = false;
    const input = $("tab-name");
    input.focus();
    input.select();
  }
}

const clock = t => new Date(t).toLocaleTimeString(undefined, { hour: "numeric", minute: "2-digit" });
const ANSWERS = { declined: "Declined", tentative: "Tentative", pending: "Not answered", none: "" };

/// How soon a meeting starts, as a person would say it; its start time is beside it.
function startsIn(mins) {
  if (mins < 60) return `in ${mins} min`;
  const hours = Math.round(mins / 60);
  return `in ${hours} ${hours === 1 ? "hour" : "hours"}`;
}

/// The day's meetings. A meeting's Zoom link shows as Join from joinBefore minutes ahead of its
/// start until joinAfter minutes past it, then as an amber Join late until it ends; the one under
/// way is marked, ended ones fade, and canceled ones are struck through with no Zoom at all.
/// Today opens scrolled past the meetings that have ended, so the top of the page is what's
/// coming up.
function renderCalendar() {
  const c = state.calendar, el = $("calendar");
  if (!c) { el.innerHTML = ""; return; }
  const now = Date.now() + (c.clockOffset || 0), today = new Date(); today.setHours(0, 0, 0, 0);
  const offset = Math.round((c.day - today.getTime()) / 86400000);
  const label = offset === 0 ? "Today" : offset === 1 ? "Tomorrow" : offset === -1 ? "Yesterday" : "";
  const date = new Date(c.day).toLocaleDateString(undefined, { weekday: "long", month: "short", day: "numeric" });
  let html = `<div class="daybar">
      <span class="label">${esc(label ? `${label}, ${date.split(",")[1]?.trim() || date}` : date)}</span>
      <button class="icon" data-day="-1" aria-label="Previous day"><svg width="14" height="14" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><path d="M10 3.5 5.5 8l4.5 4.5"/></svg></button>
      <button class="icon" data-day="1" aria-label="Next day"><svg width="14" height="14" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><path d="M6 3.5 10.5 8 6 12.5"/></svg></button>
      ${offset ? `<button class="pill" data-day="0">Today</button>` : ""}
    </div>`;
  if (c.access === "off") {
    html += `<div class="empty"><strong>The calendar page is off</strong>Add <span class="mono">calendar true</span> to config.kdl to list each day’s meetings here, from every account the Calendar app syncs, with each one’s Zoom link as it starts. Bridge asks macOS for calendar access the first time.</div>
      <div style="padding: 0 22px"><button class="action" data-edit>Edit config.kdl</button></div>`;
    el.innerHTML = html; return;
  }
  if (c.access === "asking") {
    html += `<div class="empty"><strong>Waiting for calendar access</strong>macOS is asking whether Bridge can read your calendars.</div>`;
    el.innerHTML = html; return;
  }
  if (c.access === "denied") {
    html += `<div class="empty"><strong>Bridge can’t read your calendars</strong>Turn on Bridge under Privacy &amp; Security › Calendars, with full access, which is what reading takes.</div>
      <div style="padding: 0 22px"><button class="action" data-privacy>Open Privacy Settings</button></div>`;
    el.innerHTML = html; return;
  }
  if (!c.meetings.length) {
    html += `<div class="empty"><strong>Nothing on the calendar</strong>${offset === 0 ? "No meetings today." : "No meetings this day."}</div>`;
    el.innerHTML = html; return;
  }
  // The meeting to mark: the one under way, else the next, and only on the day that holds now.
  const timed = offset === 0 ? c.meetings.filter(m => !m.allDay && !m.canceled && m.status !== "declined") : [];
  const current = timed.find(m => m.start - c.joinBefore * 60000 <= now && now < m.end)
    || timed.find(m => m.start > now);
  let anchored = offset !== 0;
  for (const m of c.meetings) {
    const past = !m.allDay && now >= m.end;
    const anchor = !anchored && !m.allDay && !past;
    if (anchor) anchored = true;
    const opens = m.start - c.joinBefore * 60000, closes = m.start + c.joinAfter * 60000;
    const zoom = !m.canceled && m.status !== "declined" && m.zoom && /^https:\/\//.test(m.zoom) ? m.zoom : null;
    const joinable = zoom && now >= opens && now < closes;
    const late = zoom && !m.allDay && now >= closes && now < m.end;
    const mins = Math.ceil((m.start - now) / 60000);
    const answer = m.canceled ? "Canceled" : ANSWERS[m.status] ?? "";
    let note = "", soon = false;
    if (m.canceled || m.allDay) {}
    else if (now < m.start && offset === 0) { note = startsIn(mins); soon = mins <= 60; }
    else if (now >= m.start && now < m.end) { note = `${late ? `${Math.floor((now - m.start) / 60000)} min in, ` : ""}until ${clock(m.end)}`; soon = true; }
    const meta = [note, answer, m.location && !/^https?:\/\//.test(m.location) ? m.location : ""].filter(Boolean);
    const cls = ["mt", m.allDay ? "allday" : "", past ? "past" : "", m === current ? "now" : "", Date.now() < state.callUntil && state.calls.includes(m.id) ? "call" : "", late ? "late" : "", m.status === "declined" ? "declined" : "", m.canceled ? "canceled" : ""].join(" ");
    html += `<div class="${cls}"${anchor ? ` data-anchor="${esc(m.id)}"` : ""}>
      <div class="when">${m.allDay ? "All day" : `${esc(clock(m.start))}<small>${esc(clock(m.end))}</small>`}</div>
      <div class="what"><div class="name">${esc(m.title || "Busy")}</div>${meta.length ? `<div class="meta${soon ? " soon" : ""}">${meta.map(esc).join(" · ")}</div>` : ""}</div>
      ${m.allDay ? "" : joinable ? `<button class="join" data-url="${esc(zoom)}" data-meeting="${esc(m.id)}">Join</button>`
        : late ? `<button class="join late" data-url="${esc(zoom)}" data-meeting="${esc(m.id)}">Join late</button>` : "<span></span>"}
    </div>`;
  }
  if (!anchored && c.meetings.some(m => !m.allDay)) html += `<div class="clear" data-anchor="end">No more meetings today</div>`;
  const kept = el.scrollTop;
  el.innerHTML = html + `<div class="tail"></div>`;
  scrollPastEnded(el, c.day, kept);
}

/// Tells the window how wide the calendar's widest row is, its title or its notes on one line, so
/// the panel can open at that width (CALENDAR-12). Measured when the day's meetings arrive or the
/// page opens, not on the clock's redraws, so the panel doesn't twitch as "in 12 min" counts down.
/// A row without a Join button keeps room for Join late, so the panel holds when one appears.
function fitCalendar() {
  const el = $("calendar");
  if (!el.clientWidth) return;
  const textWidth = node => {
    const range = document.createRange();
    range.selectNodeContents(node);
    return range.getBoundingClientRect().width;
  };
  el.classList.add("measuring");
  const probe = document.createElement("button");
  probe.className = "join late";
  probe.textContent = "Join late";
  el.appendChild(probe);
  const joinWidth = probe.offsetWidth;
  probe.remove();
  let widest = 0;
  for (const row of el.querySelectorAll(".mt")) {
    const what = row.querySelector(".what"), join = row.querySelector(".join");
    const text = Math.max(...Array.from(what.children, textWidth));
    const others = row.offsetWidth - what.clientWidth - (join ? join.offsetWidth : 0) + (row.classList.contains("allday") ? 0 : joinWidth);
    const margins = parseFloat(getComputedStyle(row).marginLeft) + parseFloat(getComputedStyle(row).marginRight);
    widest = Math.max(widest, Math.ceil(others + text + margins));
  }
  el.classList.remove("measuring");
  const bar = el.querySelector(".daybar");
  if (bar) {
    const style = getComputedStyle(bar), gap = parseFloat(style.columnGap) || 0;
    const parts = Array.from(bar.children, child => child.classList.contains("label") ? textWidth(child) : child.offsetWidth);
    const width = parts.reduce((a, b) => a + b, 0) + gap * (parts.length - 1) + parseFloat(style.paddingLeft) + parseFloat(style.paddingRight);
    if (widest) widest = Math.max(widest, Math.ceil(width));
  }
  post({ type: "calendarWidth", width: widest || null });
}

/// Puts the first thing still to come at the top, under the day bar, with room below for it to
/// get there; once per page opening, day, and thing to come, so it never fights the user's scroll.
function scrollPastEnded(el, day, kept) {
  if (!el.clientHeight) return;
  const target = el.querySelector("[data-anchor]");
  let top = 0;
  if (target) {
    // Where each sits in the page's content, whatever the page is scrolled to.
    const at = node => node.getBoundingClientRect().top - el.getBoundingClientRect().top + el.scrollTop;
    const tail = el.querySelector(".tail"), bar = el.querySelector(".daybar").offsetHeight;
    top = Math.max(0, at(target) - bar - 4);
    const below = at(tail) + parseFloat(getComputedStyle(el).paddingBottom);
    tail.style.height = `${Math.max(0, top + el.clientHeight - below)}px`;
  }
  const key = `${day}|${target ? target.dataset.anchor : "top"}`;
  el.scrollTop = key === state.calendarAnchor ? kept : top;
  state.calendarAnchor = key;
}

document.addEventListener("click", e => {
  const t = e.target.closest("button, a, pre.well");
  if (!t) return;
  if (t.id === "close") return post({ type: "close" });
  if (t.id === "back") return back();
  if (t.classList.contains("ev")) return open(t.dataset.id);
  if (t.dataset.session) return post({ type: "showSession", session: t.dataset.session });
  if (t.dataset.reveal) return post({ type: "reveal", path: t.dataset.reveal });
  if (t.dataset.url) { e.preventDefault(); return post({ type: "open", url: t.dataset.url, meeting: t.dataset.meeting }); }
  if ("edit" in t.dataset) return post({ type: "editSettings" });
  if ("privacy" in t.dataset) return post({ type: "calendarPrivacy" });
  if (t.dataset.day !== undefined) { state.calendarAnchor = null; return post({ type: "calendarDay", step: Number(t.dataset.day) }); }
  if (t.dataset.open === "fonts") {
    state.fontsOpen = true;
    renderSettings();
    document.querySelector(`.font[aria-checked="true"]`)?.focus();
    return;
  }
  if (t.dataset.set && t.dataset.value !== undefined) {
    state.fontsOpen = false;
    if (t.getAttribute("aria-checked") !== "true") post({ type: "setSetting", key: t.dataset.set, value: t.dataset.value });
    renderSettings();
    document.querySelector(`[data-open="fonts"]`)?.focus();
    return;
  }
  if (t.dataset.set && t.tagName === "BUTTON") {
    const c = controlOf(t.dataset.set);
    if (!c) return;
    const value = c.kind === "toggle" ? !c.value : Math.round((c.value + Number(t.dataset.step) * (c.step || 1)) * 100) / 100;
    return post({ type: "setSetting", key: c.key, value });
  }
  if (t.dataset.copy) {
    post({ type: "copy", text: t.dataset.copy });
    clearTimeout(t.copiedTimer);
    t.innerHTML = CHECK_ICON; t.classList.add("done");
    t.copiedTimer = setTimeout(() => { t.innerHTML = COPY_ICON; t.classList.remove("done"); }, 1200);
    return;
  }
  if (t.matches("pre.well.clipped")) t.classList.add("open");
});
document.addEventListener("keydown", e => {
  const command = e.target.closest?.("input.command");
  if (command && e.key === "Enter") { e.preventDefault(); command.blur(); }
  // Escape puts back what the field held, and only then closes the page.
  else if (command && e.key === "Escape" && command.value !== command.defaultValue) { e.preventDefault(); command.value = command.defaultValue; }
  else if (e.key === "Escape" && state.open) { e.preventDefault(); back(); }
  else if (e.key === "Escape" && state.fontsOpen) {
    e.preventDefault();
    state.fontsOpen = false;
    renderSettings();
    document.querySelector(`[data-open="fonts"]`)?.focus();
  }
  // With nothing open inside it to fold, Escape closes the panel and hands back the keyboard.
  else if (e.key === "Escape") { e.preventDefault(); post({ type: "close" }); }
});
document.addEventListener("change", e => {
  const t = e.target;
  if (t.matches("select[data-set], input.command")) post({ type: "setSetting", key: t.dataset.set, value: t.value });
  // A slider writes where it comes to rest; while it moves, only the page follows it.
  if (t.matches("input[type=range][data-set]")) post({ type: "setSetting", key: t.dataset.set, value: Number(t.value) });
});
document.addEventListener("input", e => {
  const t = e.target;
  if (!t.matches("input[type=range][data-set]")) return;
  const c = controlOf(t.dataset.set), v = Number(t.value), box = t.closest(".notched");
  if (!c || !box) return;
  box.style.setProperty("--p", along(c, v));
  box.querySelector(".rail").innerHTML = notches(c, v);
  box.querySelectorAll(".marks span").forEach((m, i) => m.classList.toggle("on", Math.abs(c.marks[i] - v) < 1e-9));
  t.setAttribute("aria-valuetext", percent(v));
  const readout = document.querySelector(`[data-readout="${CSS.escape(t.dataset.set)}"]`);
  if (readout) readout.textContent = percent(v);
});
$("settings-filter").addEventListener("input", e => { state.settingsFilter = e.target.value.trim(); renderSettings(); });
setInterval(() => document.querySelectorAll("time[data-t]").forEach(t => (t.textContent = ago(+t.dataset.t))), 30000);
// Join comes and goes by the clock, so the calendar redraws itself while it shows.
setInterval(() => { if (state.page === "calendar") renderCalendar(); }, 15000);
render();
</script>
</body>
</html>
"""#
}
