var __defProp = Object.defineProperty;
var __defNormalProp = (obj, key2, value) => key2 in obj ? __defProp(obj, key2, { enumerable: true, configurable: true, writable: true, value }) : obj[key2] = value;
var __publicField = (obj, key2, value) => __defNormalProp(obj, typeof key2 !== "symbol" ? key2 + "" : key2, value);

// entry/src/main/ets/core/device-link/portable/discovery.js
var jt = Object.defineProperty;
var Yt = (e, n, o) => n in e ? jt(e, n, { enumerable: true, configurable: true, writable: true, value: o }) : e[n] = o;
var a = (e, n, o) => Yt(e, typeof n != "symbol" ? n + "" : n, o);
function ae(e, n) {
  let o = setTimeout(e, n);
  return o.unref?.(), o;
}
var G = class {
  constructor(n, o, r, s) {
    a(this, "peers", n);
    a(this, "publish", o);
    a(this, "withdraw", r);
    a(this, "stopListening", s);
    a(this, "previous", /* @__PURE__ */ new Map());
    a(this, "answered", /* @__PURE__ */ new Map());
    a(this, "nextAnswerAt", 0);
    a(this, "retry");
    a(this, "rebind");
    a(this, "expiry");
    a(this, "delay", 15e3);
  }
  get advertising() {
    return this.expiry !== void 0;
  }
  get waitingForPort() {
    return this.rebind !== void 0;
  }
  networkChanged() {
    this.cancelRetry(), this.end(), this.waitingForPort || (this.rebind = ae(() => this.sync(true), 1e3));
  }
  sync(n = false) {
    let o = this.peers();
    if (!o.size) {
      this.pause();
      return;
    }
    if (this.waitingForPort) {
      if (!n) return;
      clearTimeout(this.rebind), this.rebind = void 0;
    }
    let r = false, s = false;
    for (let [c, i] of o) {
      if (i === "direct") continue;
      r = true;
      let l = this.previous.get(c);
      (!l || l === "direct" || l === "offline" && i === "online") && (s = true);
    }
    this.previous = o;
    for (let c of this.answered.keys()) (!o.has(c) || o.get(c) === "direct") && this.answered.delete(c);
    if (!r && !n) {
      this.cancelRetry(), this.end();
      return;
    }
    (n || s) && this.cancelRetry(), this.retry === void 0 && (r && (this.retry = ae(() => {
      this.retry = void 0, this.sync();
    }, Math.round(this.delay * (0.8 + Math.random() * 0.2))), this.delay = Math.min(3e5, this.delay * 2)), (n || !this.advertising) && this.open());
  }
  answer(n, o) {
    if (this.waitingForPort || this.advertising && !o) return;
    let r = performance.now();
    if (r < this.nextAnswerAt || r < (this.answered.get(n) ?? 0)) return;
    let s = this.peers().get(n);
    if (!s || s === "direct") return;
    let c = this.advertising ? o?.() : this.open(), i = this.expiry, l = () => {
      i === void 0 || this.expiry !== i || (this.nextAnswerAt = r + 8e3, this.answered.set(n, r + 3e5));
    };
    c instanceof Promise ? c.then((b) => {
      b && l();
    }) : c !== false && l();
  }
  open() {
    return clearTimeout(this.expiry), this.expiry = ae(() => this.end(), 8e3), this.publish();
  }
  end() {
    this.advertising && (clearTimeout(this.expiry), this.expiry = void 0, this.withdraw());
  }
  cancelRetry() {
    clearTimeout(this.retry), this.retry = void 0, this.delay = 15e3;
  }
  pause() {
    this.cancelRetry(), clearTimeout(this.rebind), this.rebind = void 0, this.previous = /* @__PURE__ */ new Map(), this.answered.clear(), this.nextAnswerAt = 0, this.end(), this.stopListening();
  }
};
function E(e) {
  if (typeof e != "string" || e.length < 1 || e.length > 128) throw new Error("Invalid sharedTask device identifier");
  return e;
}
function S(e) {
  if (typeof e != "string" || !/^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$/.test(e)) throw new Error("Invalid providerShare identifier");
  return e;
}
var $ = 2 * 1024 * 1024;
var xr = 4 * 1024 * 1024;
function z(e) {
  function n(i) {
    return JSON.stringify([e, i.shareId, i.role, i.role === "guest" ? i.memberId : null, i.deviceId]).padEnd(129, "~");
  }
  function o(i, l) {
    return n({ shareId: S(i), role: "host", deviceId: E(l) });
  }
  function r(i, l, b) {
    return n({ shareId: S(i), role: "guest", memberId: S(l), deviceId: E(b) });
  }
  function s(i) {
    if (typeof i != "string" || i.length <= 128 || i.length > 2048) return null;
    try {
      let l = JSON.parse(i.replace(/~+$/, ""));
      if (!Array.isArray(l) || l.length !== 5 || l[0] !== e) return null;
      let [, b, R, I, D] = l, f = S(b), y = E(D), k;
      if (R === "host" && I === null) k = { shareId: f, role: R, deviceId: y };
      else if (R === "guest") k = { shareId: f, role: R, deviceId: y, memberId: S(I) };
      else return null;
      return n(k) === i ? k : null;
    } catch {
      return null;
    }
  }
  function c(i) {
    return s(i) !== null;
  }
  return { host: o, guest: r, parse: s, isPeer: c };
}
var { host: Xt, guest: Zt, parse: le, isPeer: qe } = z("device-share");
var { host: Ke, guest: Ge, parse: C, isPeer: ce } = z("provider-share");
var ue = "local-db:sessions:delete-status:v1";
var rn = "cindy-oss-attach";
var on = "xdt-oss-attach";
var Ai = `${rn}://m/`;
var Si = `${on}://m/`;
var Ti = 2 * 1024 ** 3;
var j = "maker:composer-draft:get";
var Ze = "maker:composer-draft:list";
var Y = "maker:composer-draft:mutate";
var Oi = 512 * 1024;
var xi = 512 * 1024;
var Li = 512 * 1024;
var Mi = 720 * 60 * 60 * 1e3;
var Bi = 20 * 1024 * 1024;
var Je = 3e4;
var Ui = 15 * 6e4;
var M = "device-link:file-peer";
var Wi = 128 * 1024;
var qi = 1024 * 1024;
var Ki = 16 * 1024;
var Gi = 2 * 1024 * 1024 * 1024;
var an = 5 * 6e4;
var pe = 256 * 1024;
var ln = 60 * 6e4;
var $i = 4 * 1024 * 1024;
var zi = Math.ceil(1048576 / 3) * 4;
var Qe = "maker:machine:status";
var fe = "device-link:agent-net-switch:v1";
var he = "device-link:ssh-access:v1";
var h = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJfYPtO9L0UmsOJcs+BJ3iMNHFGtQIONiQHLRdZfuvr7";
var X = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMaGP9ZBWsUOAER5H5Zf4eYmzMBURk1Zj2heBDSMKSOi";
var A = { user: "ubuntu", port: 22, addresses: [{ kind: "public", host: "203.0.113.7" }, { kind: "lan", host: "10.0.0.5" }, { kind: "mdns", host: "studio.local" }], hostKeys: [X] };
var Zi = { publicKey: { valid: [{ input: h, expected: { publicKey: h, comment: null } }, { input: `${h} dash@laptop
`, expected: { publicKey: h, comment: "dash@laptop" } }, { input: `  ${X}	work key  `, expected: { publicKey: X, comment: "work key" } }], invalid: ["", `from="10.0.0.1" ${h}`, `command="/bin/true" ${h}`, `${h}
${X}`, `${h}\r
\r
`, `${h} bad\0comment`, "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAAAgQDP863DXU2kt+JxGl4OIGkm5niIiGGWywhJGTjR7FoN", "sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAIJfYPtO9L0UmsOJcs+BJ3iMNHFGtQIONiQHLRdZfuvr7", "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJfYPtO9L0UmsOJcs+BJ3iMNHFGtQIONiQHLRdZfuvr", "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJfYPtO9L0UmsOJcs+BJ3iMNHFGtQIONiQHLRdZfuvr7==", "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAQJfYPtO9L0UmsOJcs+BJ3iMNHFGtQIONiQHLRdZfuvr7", `${h} ${"x".repeat(4096)}`] }, request: { valid: [{ input: { action: "status" }, expected: { action: "status" } }, { input: { action: "status", future: true }, expected: { action: "status" } }, { input: { action: "enroll", requestId: "enroll-0001", publicKey: h }, expected: { action: "enroll", requestId: "enroll-0001", publicKey: h } }, { input: { action: "withdraw", requestId: "withdraw_0001" }, expected: { action: "withdraw", requestId: "withdraw_0001" } }], invalid: [null, [], { action: "unknown" }, { action: "enroll", requestId: "short", publicKey: h }, { action: "enroll", requestId: "enroll-0001", publicKey: `${h} comment` }, { action: "enroll", requestId: "enroll-0001", publicKey: `${h}
` }, { action: "enroll", requestId: "enroll-0001", publicKey: `no-pty ${h}` }, { action: "enroll", requestId: "enroll-0001" }, { action: "withdraw", requestId: "has space 0001" }, { action: "withdraw" }] }, status: { valid: [{ input: { version: 1, enabled: true, blocked: null, authorized: true, revision: 42, endpoint: A }, expected: { version: 1, enabled: true, blocked: null, authorized: true, revision: 42, endpoint: A } }, { input: { version: 2, enabled: true, blocked: "NEW_REASON", authorized: false, revision: 0, extra: { a: 1 }, endpoint: { ...A, addresses: [{ kind: "relay", host: "r.example.com" }, { kind: "lan", host: "fd00::5" }] } }, expected: { version: 2, enabled: true, blocked: "UNKNOWN", authorized: false, revision: 0, endpoint: { ...A, addresses: [{ kind: "lan", host: "fd00::5" }] } } }, { input: { version: 1, enabled: true, blocked: null, authorized: true, revision: 7, endpoint: { ...A, addresses: [{ kind: "lan", host: `a.local
ProxyCommand evil` }], hostKeys: [`${h}
Host *`] } }, expected: { version: 1, enabled: true, blocked: null, authorized: true, revision: 7, endpoint: { ...A, addresses: [], hostKeys: [] } } }, { input: { version: 1, enabled: true, blocked: null, authorized: true, revision: 8, endpoint: { ...A, user: `root
Host *` } }, expected: { version: 1, enabled: true, blocked: null, authorized: true, revision: 8, endpoint: null } }, { input: { version: 1, enabled: false, blocked: "PLATFORM_UNSUPPORTED", authorized: false, revision: 3, endpoint: null }, expected: { version: 1, enabled: false, blocked: "PLATFORM_UNSUPPORTED", authorized: false, revision: 3, endpoint: null } }, { input: { version: 1, enabled: true, blocked: null, authorized: true, revision: 11, endpoint: A, transports: ["quic", "tunnel", "tunnel"] }, expected: { version: 1, enabled: true, blocked: null, authorized: true, revision: 11, endpoint: A, transports: ["tunnel"] } }, { input: { version: 1, enabled: true, blocked: null, authorized: true, revision: 12, endpoint: A, transports: "tunnel" }, expected: { version: 1, enabled: true, blocked: null, authorized: true, revision: 12, endpoint: A } }], invalid: [null, { enabled: "yes", blocked: null, authorized: true, revision: 1, endpoint: null }, { enabled: true, blocked: null, authorized: true, revision: -1, endpoint: null }, { enabled: true, blocked: null, authorized: true, revision: 1.5, endpoint: null }, { enabled: true, blocked: null, revision: 1, endpoint: null }] }, announce: { valid: [{ input: { version: 1, enabled: true, revision: 9, authorized: false }, expected: { version: 1, enabled: true, revision: 9, authorized: false } }, { input: { enabled: false, revision: 0, authorized: false, extra: "x" }, expected: { version: 1, enabled: false, revision: 0, authorized: false } }], invalid: [null, { enabled: true, revision: "9", authorized: false }, { enabled: true, revision: 9 }] } };
var et = "device-link:ssh-tunnel:v1";
var cn = Math.ceil(10922.666666666666) * 4;
var p = "tunnel_0123456789abcdef";
var Z = "A".repeat(cn - 4) + "AAA=";
var Qi = { request: { valid: [{ input: { action: "open", tunnelId: p }, expected: { action: "open", tunnelId: p } }, { input: { action: "open", tunnelId: p, future: 1 }, expected: { action: "open", tunnelId: p } }, { input: { action: "write", tunnelId: p, seq: 0, data: "U1NILTIuMC0=" }, expected: { action: "write", tunnelId: p, seq: 0, data: "U1NILTIuMC0=" } }, { input: { action: "write", tunnelId: p, seq: 7, data: "AA==" }, expected: { action: "write", tunnelId: p, seq: 7, data: "AA==" } }, { input: { action: "read", tunnelId: p, offset: 0 }, expected: { action: "read", tunnelId: p, offset: 0 } }, { input: { action: "read", tunnelId: p, offset: 65536 }, expected: { action: "read", tunnelId: p, offset: 65536 } }, { input: { action: "close", tunnelId: p }, expected: { action: "close", tunnelId: p } }], invalid: [null, [], { action: "open" }, { action: "open", tunnelId: "short" }, { action: "open", tunnelId: `${p}/../x` }, { action: "connect", tunnelId: p, host: "10.0.0.5", port: 22 }, { action: "write", tunnelId: p, seq: 0, data: "" }, { action: "write", tunnelId: p, seq: -1, data: "AA==" }, { action: "write", tunnelId: p, seq: 1.5, data: "AA==" }, { action: "write", tunnelId: p, seq: 0, data: "AA=" }, { action: "write", tunnelId: p, seq: 0, data: `A
A=` }, { action: "write", tunnelId: p, seq: 0, data: `${Z}AAAA` }, { action: "write", tunnelId: p, seq: 0 }, { action: "read", tunnelId: p }, { action: "read", tunnelId: p, offset: "0" }] }, readReply: { valid: [{ offset: 0, input: { offset: 0, data: "", eof: false }, expected: { offset: 0, data: "", eof: false } }, { offset: 9, input: { offset: 9, data: Z, eof: true, extra: 1 }, expected: { offset: 9, data: Z, eof: true } }], invalid: [{ offset: 0, input: null }, { offset: 0, input: { offset: 4, data: "", eof: false } }, { offset: 0, input: { offset: 0, data: "", eof: "no" } }, { offset: 0, input: { offset: 0, data: `${Z}AAAA`, eof: false } }] } };
var tt = "device-link:web-tunnel:v1";
var io = 32 * 1024;
var oo = 30 * 6e4;
var ge = "device-link:peer-app-update:v1";
var me = "device-link:remote-settings:v1";
var J = "device-link:wol:wake:v1";
var ye = 15e3;
var uo = 15 * 6e4;
var be = "device-link:voice:call";
var Q = "device-link:remote-terminal:v1";
var Ee = "provider-group:remote";
var ee = "provider-group:changed";
var V = "maker:remote-agent:v1";
var dn = ["claude-code", "codex", "pi"];
var yo = [...dn, "acp"];
var un = 512 * 1024;
var pn = 64 * 1024 * 1024;
var bo = pn / un;
var Eo = 1024 * 1024;
var Ro = 512 * 1024;
var ko = 1536 * 1024;
var Ao = 64 * 1024;
var So = 768 * 1024;
var Io = 3 * 1024 * 1024;
var _o = 2 * 1024 * 1024;
var nt = "maker:orca:remote-worker:caps";
var rt = "maker:orca:remote-worker:models";
var Re = "maker:orca:remote-worker:open";
var te = "maker:orca:remote-worker:worktree:v1";
var it = "maker:orca:remote-worker:archive";
var ot = "maker:orca:remote-worker:release";
var st = "maker:orca:remote-worker:bridge";
var at = "maker:orca:execution-devices";
var ke = "maker:task-copy";
var Ae = "maker:setup-snapshot";
var Se = "maker:setup-transfer";
var Co = Math.ceil(716800 / 3) * 4;
var lt = "maker:companion-cloud:caps";
var ct = "maker:companion-live:read";
var dt = "maker:companion-cloud:targets";
var Ie = "maker:companion-cloud:hand-over";
var _e = "maker:companion-cloud:flush";
var ut = "maker:remote-resources:manifest";
var ve = "maker:remote-resources:list";
var fn = "maker:remote-resources:get";
var pt = "maker:remote-resources:invoke";
var ft = [ut, ve, fn, pt];
var Oo = 64 * 1024;
var mt = "agent-island:task-activity";
var Te = "maker:plugin-engines:changed";
var we = "maker:controlled-plugin-engines:changed";
var ne = 8e3;
var W = { captureReadyMs: 1e4, platformStatusMs: 8e3, platformHandshakeMs: 13e3, sourcesMs: 5e3, hostMs: 18e3 };
var Pe = W.captureReadyMs + W.platformStatusMs + W.platformHandshakeMs + W.sourcesMs + W.hostMs + 5e3;
var Fo = { iceConfigMs: ne, iceConfigBridgeMs: 500, maxCandidates: 128, batchSize: 16, pollMs: 250, exchangeMs: 3e4, disconnectedMs: 5e3, answerMs: Pe + 2e3, connectMs: 15e3, autoDirectConnectMs: 6e3, legacyGatherMs: 5e3, stableMs: 3e4, retryMs: [1e3, 3e3, 8e3] };
var Ce = "device-link:ai-virtual-display:v1";
var yt = "maker:remote-plugin:v1";
var Et = "device-link:subscribe";
var kn = "device-link:unsubscribe";
var An = "local-db:history:messages";
var Rt = "local-db:history:query";
var De = "maker:session:handoff";
var Sn = "maker:input:session-reference-capability";
var In = "device-link:media:fetch";
var _n = "device-link:usage-widget:snapshot:v1";
var vn = "device-link:voice:transcribe";
var Tn = "device-link:voice:credential-sync";
var wn = "device-link:telegram:status";
var Pn = "device-link:telegram:set-online";
var Cn = "device-link:voice:dictionary-learning";
var Dn = "device-link:voice:dictionary:get";
var Nn = "device-link:voice:dictionary:mutate";
var Ne = "maker:session:create-and-enqueue";
var On = ["maker:create-session", Ne, "maker:close-session", "maker:abort-session", "maker:send", "maker:mcp-apps:v1", "maker:answer-plugin-call:v1", De, "maker:steer", "maker:session:prewarm", "maker:list-active", "maker:any-session-in-turn", "maker:session-in-turn", "maker:review:start", Sn, "maker:input:get-projection", "maker:input:enqueue", "maker:input:compact", "maker:compact-session", "maker:input:steer", "maker:input:stop", "maker:input:resume", "maker:images:retry", "maker:input:retry-last-error", "maker:input:clear-error", "maker:input:cancel-usage-limit-wait", "maker:input:remove", "maker:input:update-text", "maker:input:update-content", "maker:input:move", "maker:input:set-expanded", "maker:input:set-interaction-lock", "maker:input:set-edit-lock", "maker:input:set-hold", "maker:input:clear-session", "maker:persist-turn-error-deferred", "maker:resolve-interaction", "maker:get-pending-interactions", "maker:set-model", "maker:switch-session-agent", "maker:get-session-agent-switch-intent", "maker:set-effort", "maker:set-permission-mode", "maker:set-fast-mode", "maker:set-thinking-enabled", "maker:set-plan-mode", "maker:set-context-window-budget", "maker:get-context-window-bounds", "maker:model-context-limit:get", "maker:set-extra-dirs", "maker:set-writable-dirs", "maker:get-session-tree", "maker:navigate-session-tree", "maker:set-session-model-pref", "model-groups:get", "model-groups:resolve", "model-groups:commit", "model-groups:bind-session", "model-groups:unbind-session", "model-groups:get-session-binding", "model-groups:switch-offer", "model-groups:route-note", "maker:get-capabilities", "maker:list-available-agents", "maker:list-plugin-engines", "maker:refresh-plugin-engines", "maker:get-plugin-engine-usage", "maker:get-new-maker-defaults", j, Ze, Y, "maker:model-favorites:get", "maker:model-favorites:apply", "maker:worker-roles:get", "maker:worker-roles:apply", "maker:worker-permission-preference", "maker:apply-new-maker-draft-pref", "maker:apply-new-maker-worktree-pref", "maker:get-new-maker-worktree-branch-pref", "maker:apply-new-maker-worktree-branch-pref", "sidebar-settings:get-project-order", "sidebar-settings:apply-project-order", "sidebar-settings:get-project-aliases", "sidebar-settings:set-project-info", "sidebar-settings:list-project-imports", "sidebar-settings:cancel-project-import", "sidebar-settings:dismiss-project-import", "sidebar-settings:get-project-icon-image", "sidebar-settings:get-project-auto-icon", "maker:provider:list", "maker:provider:models-auto-refresh", "maker:provider-share:received-catalogs", "maker:model-catalog:read", "maker:git-safety:get", "git-context:get-for-session", "git-context:pr-refs:list", "git-context:pr-refs:list-all", "git-context:pr-refs:manage", "git-context:pr-status", "git-context:mr-status", "git-context:github-read", ...ft, "maker:settings:navigate", "local-db:sessions:list", "local-db:task-tags:execute", "local-db:sessions:get", ue, "local-db:sessions:get-many", "local-db:conversations:search", An, Rt, "local-db:messages:list", "local-db:messages:view", "local-db:messages:work-details", "local-db:messages:view-intent", "local-db:messages:around", "local-db:messages:around-client-id", "local-db:messages:nav-index", "local-db:messages:estimatedSessionValue", "local-db:recent-workdirs:list", "local-db:project-aliases:list", "local-db:recent-workdirs:remove", "local-db:sessions:patch-meta", "local-db:sessions:project-archive", "local-db:sessions:discard-unused", "local-db:sessions:interrupted-pending", "local-db:sessions:ack-interrupted", "local-db:messages:dismiss-error", "maker:message:delete", Et, kn, In, M, ke, Ae, Se, fe, he, et, tt, ge, me, J, V, Ee, vn, Tn, Cn, Dn, Nn, be, Q];
var xn = ["maker:schedule:list", "maker:schedule:get", "maker:schedule:create", "maker:schedule:update", "maker:schedule:delete", "maker:schedule:pause", "maker:schedule:resume", "maker:schedule:run-now", "maker:schedule:list-runs", "maker:schedule:list-sidebar-index-runs", "maker:schedule:list-cost-summaries", "maker:schedule:delete-run", "maker:schedule:get-runtime-state", "maker:schedule:get-inflight-count", "maker:schedule:get-unread-count", "maker:schedule:mark-run-read", "maker:schedule:mark-all-runs-read", "maker:schedule:mark-schedule-runs-read", "maker:schedule:list-templates", "maker:schedule:create-from-template", "maker:schedule:script-capability-status", "maker:schedule:webhook-status", "maker:schedule:webhook-receiver", "maker:schedule:webhook-account", "maker:schedule:webhook-release", "maker:schedule:webhook-restore", "notification:clear-session-attention", "notification:mark-session-unread", mt, "agent-island:completion-action", "maker:project-automation:reconcile", "maker:project-automation:pending-imports", "maker:project-automation:list-consents", "maker:project-automation:revoke-consent", "maker:project-automation:upsert-schedule", "maker:project-automation:remove-schedule", "maker:worker:create", "maker:worker:project-context", "maker:worker:dispatch-ui-assignment", "maker:worker:list", "maker:worker:switch-focus", "maker:worker:idle", "maker:worker:acknowledge-done", "maker:worker:archive", "maker:worker:update", "maker:team:end", "maker:session:enable-orca", "maker:session:disable-orca", "maker:mark-orca-role", "maker:collaboration-settings:get", "local-db:orca-workflows:get-by-lead", "local-db:orca-workflows:get-by-worker-session", "local-db:orca-workflows:list-workers-by-lead", nt, st, rt, te, Re, it, ot, at, yt, Qe, lt, ct, dt, Ie, _e, "maker:rewind:preview", "maker:rewind:commit", "maker:turn-change-set:apply", "maker:fork", "maker:side-chat:v1", "maker:side-chat:list:v1", "maker:fork-strip-encrypted", "maker:generate-title", "maker:regenerate-title", "maker:predict-prompt", "maker:get-context-usage", "maker:get-workflow-progress", "maker:background-task:output-tail", "maker:session-background-tasks:list", "maker:session-background-activity", "maker:agent-task:stop", "maker:session-background-tasks:stop", "local-db:subagent-runs:list", "local-db:subagent-runs:detail", "local-db:subagent-runs:transcript", "maker:pi-subagent:control", "maker:goal:set", "maker:goal:clear", "maker:goal:get-status", "maker:goal:pause", "maker:goal:resume", "maker:goal:update", "maker:agent:status", "maker:agent:binary-version", "maker:auth:get-state", "maker:usage:today", "maker:usage:account", "maker:usage:codex-rate-limits", "maker:subscription-accounts", "maker:subscription-pool:quota", "maker:usage:codex-rate-limit-reset", "maker:usage:codex-reset-auto-use", _n, "maker:usage:claude-subscription", "maker:usage:xai-subscription", "maker:usage:zhipu-coding-plan", "maker:usage:kimi-coding", "maker:usage:opencode-go", "maker:claude-session-route:get", "maker:usage:model-pricing", "maker:usage:device-rows", "maker:api-key:present", "local-db:bots:list", "local-db:bots:get", "local-db:bots:dm-thread:list", "local-db:bots:dm-thread:ensure", "local-db:bots:autonomy:glance", "maker:bot-delegations:list", "maker:bot-delegation:cancel", "maker:bot-direct-message-thread:get", "maker:memory:get", "maker:memory:get-settings", "maker:list-desktop-commands", "maker:list-agent-commands", "maker:list-agent-skills", "maker:list-customizations", "maker:scan-at-resources", "ghosts:composer-list", "maker:plugins:list", "maker:plugins:get-state", "fs:resolve-path", "fs:resolve-path-batch", "fs:list-dir", "fs:stat-path", "fs:mkdir-p", "file-browser:remote-op", "git-review:remote-op", "text-file:read-preview", "learn:start", "learn:list-runs", "learn:get-proposal-diff", "learn:apply", "learn:discard", "learn:cancel", "desktop-cmd:run", "worktree:detect-cwd", "worktree:list-branches", "worktree:list-sparse-profiles", "worktree:checkout", "worktree:branch-sync-status", "worktree:sync-branch", "worktree:suggest-name", "worktree:create", "worktree:discard-precreated", "worktree:cancel-precreated", "worktree:removal-preview", "worktree:restore-status", "worktree:restore-for-session", wn, Pn];
var Oe = /* @__PURE__ */ new Set(["maker:shared-task", "device-link:plugin-oauth:v3", "device-link:remote-desktop:v1", Ce, ...On, ...xn]);
var Ln = { "maker:review:start": 9e4, "maker:turn-change-set:apply": 9e4, [M]: 3e4, [Y]: Je, "device-link:remote-desktop:v1": Pe, [Ce]: 15e3, "desktop-cmd:run": 4e4, "worktree:create": 3e5, "worktree:restore-for-session": 3e5, "maker:create-session": 12e4, [Ne]: 12e4, "maker:session:enable-orca": 12e4, "maker:worker:create": 12e4, "worktree:sync-branch": 9e4, "worktree:discard-precreated": 6e4, "worktree:cancel-precreated": 6e4, "maker:compact-session": 11 * 6e4, "maker:predict-prompt": 45e3, "maker:answer-plugin-call:v1": 5 * 6e4 + 3e4, "maker:worker:dispatch-ui-assignment": 65e3, [De]: 65e3, [te]: 18e4, [Re]: 6e4, [Ie]: 42e4, [_e]: 42e4, [Ae]: 6e4, [Se]: 3e5, [fe]: 15e3, [ge]: 2e4, [me]: 3e4, [J]: ye, "local-db:sessions:list": 12e3, "local-db:sessions:get": 12e3, [ue]: 12e3, "local-db:sessions:get-many": 12e3 };
var Fn = ["CapsLock", "ShiftRight", "ControlRight", "AltRight", "MetaRight"];
var Hn = [..."ABCDEFGHIJKLMNOPQRSTUVWXYZ".split("").map((e) => `Key${e}`), ..."0123456789".split("").map((e) => `Digit${e}`), ...Array.from({ length: 12 }, (e, n) => `F${n + 1}`), "Enter", "Escape", "Tab", "Space", "Backspace", "Delete", "Insert", "Home", "End", "PageUp", "PageDown", "ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight", "ShiftLeft", "ControlLeft", "AltLeft", "MetaLeft", "Minus", "Equal", "BracketLeft", "BracketRight", "Backslash", "Semicolon", "Quote", "Backquote", "Comma", "Period", "Slash", ...Fn];
var Fs = new Set(Hn);
var Oa = 16 * 6e4;
var xa = 61 * 6e4;
var La = 4 * 1024;
var Wn = 12;
var St = 4;
var ja = Math.max(1, St - 2);
var qn = 2;
var Ya = Wn - St - qn;
var Qa = 30 * 6e4;
var It = /* @__PURE__ */ new Set(["maker:provider:changed", "maker:agents:changed", "maker:model-catalog:changed", ee]);
var el = 8 * 1024 * 1024;
var Gn = "subscription-accounts:changed";
var ul = /* @__PURE__ */ new Set([...It, Te, we, Gn]);
var bl = 4 * 1024 * 1024;
var El = 2 * 1024 * 1024;
var $n = 32 * 1024;
var zn = 128 * 1024;
var Sl = 4 * 1024 * 1024;
var jn = 16 * 1024 * 1024;
var Yn = 16 * 1024 * 1024;
var Xn = 8 * 1024 * 1024;
var Tt = 2e3;
var wt = 5;
var Pt = 8;
var Zn = 5 * 6e4;
var Jn = 8 * 1024 * 1024;
var _l = Jn / 2;
var xl = 4 * 1024;
var Ll = 4 * 1024 * 1024;
var Ml = 4 * 1024;
var er = ['"source":"pi"', '"source":"codex"', '"agentKind":"codex"', '"agentKind":"pi"', '"remoteContentTruncated":true', '"mobileToolResultProjected":true', "\\n[remote content truncated]", '"outputOmitted":true', '"inputSummary":"', '"processMedia":[', '{"sessionId":"","patch":{"title":"","status":"archived"}}', '{"sessionId":"","activity":{"status":"idle","isRunning":false,"updatedAt":,"unread":false,"title":"","lastMessagePreview":""}}', '{"sessionId":"","status":"idle"}', '{"sessionId":"","status":"running"}', '{"sessionId":""}', '{"type":"done","data":{"type":"result","subtype":"success","is_error":false,"duration_ms":,"num_turns":,"result":"","stop_reason":"end_turn","total_cost_usd":,"usage":{"input_tokens":,"output_tokens":,"cache_read_input_tokens":,"cache_creation_input_tokens":},"modelUsage":{},"requestUsage":{},"usageSegments":[],"usageSegmentsComplete":true},"source":"claude-code"}', '{"type":"status","data":{"status":"Done","tokenUsage":,"contextTokens":,"contextWindow":,"outputTokens":,"durationMs":,"tokenSpeed":,"generationReliable":false,"generationActive":false,"requestUsage":{"epoch":,"models":[{"model":"claude-","inputTokens":,"outputTokens":,"cacheReadTokens":,"cacheCreateTokens":}]},"isRunning":false},"source":"claude-code"}', '{"type":"usage","data":{"inputTokens":,"outputTokens":,"cacheReadTokens":,"cacheCreationTokens":,"contextTokens":,"contextWindow":}}', '{"sessionId":"","message":{"id":"","rowid":,"clientId":"","sessionId":"","role":"tool_result","content":"","toolUseId":"toolu_","agentMeta":{"uuid":"","sdkSessionId":"","model":"claude-","requestId":"req_"},"agentKind":"cc","createdAt":"2026-"}}', '"role":"user"', '"role":"thinking"', '"role":"tool_use","content":{"toolName":"","input":{}}', '"role":"assistant"', '{"type":"tool_result_full","data":{"toolUseId":"toolu_","fullText":""}}', '{"type":"tool_result","data":{"summary":"","toolUseIds":["toolu_"]}}', '{"type":"tool_result","data":{"toolUseId":"toolu_","content":"","isError":false},"source":"claude-code"}', '"toolName":"TodoWrite","input":{"todos":[{"content":"","status":"pending","activeForm":""}]}', '"toolName":"Write","input":{"file_path":"","content":""}', '"toolName":"Edit","input":{"file_path":"","old_string":"","new_string":"","replace_all":false}', '"toolName":"Grep","input":{"pattern":"","path":"","output_mode":"content","-n":true}', '"toolName":"Read","input":{"file_path":""}', '{"type":"tool_use","data":{"toolUseId":"toolu_","toolName":"Bash","input":{"command":"","description":""}},"source":"claude-code"}', '{"type":"status","data":{"status":"Generating...","isRunning":true},"source":"claude-code"}', '{"type":"thinking","data":{"stage":"start","blockId":"thinking-","startedAt":}', '{"type":"thinking","data":{"stage":"final","blockId":"thinking-","text":"","durationMs":}', '{"type":"thinking","data":{"stage":"delta","blockId":"thinking-","text":""},"source":"claude-code"', '{"type":"text","data":{"text":"","isFinal":true},"source":"claude-code"', '{"sessionId":"","events":[{"sessionId":"","event":{"type":"text","data":{"text":"","isFinal":false},"source":"claude-code","agentMeta":{"uuid":"","sdkSessionId":"","model":"claude-","requestId":"req_"},"turnOrigin":{"kind":"user"},"turnAttemptToken":},"persistId":""}]}'];
var Ct = er.join("");
if (!/^[\x20-\x7e]*$/.test(Ct)) throw new Error("PUSH_TRANSFER_DICTIONARY_V1 must be printable ASCII");
var ql = 512 * 1024;
var ar = 128 * 1024;
var gr = 4 * 1024 * 1024;
var Le = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
var re = Uint8Array.from(Le, (e) => e.charCodeAt(0));
var Lt = new Int16Array(128).fill(-1);
for (let e = 0; e < Le.length; e++) Lt[Le.charCodeAt(e)] = e;
var Ot = typeof TextEncoder < "u" ? new TextEncoder() : null;
var xt = 12288;
function Me(e) {
  let n = e.length;
  if (n === 0) return "";
  let o = [], r = [];
  for (let s = 0; s < n; s += xt) {
    let c = Math.min(n, s + xt);
    r.length = 0;
    for (let i = s; i < c; i += 3) {
      let l = e[i], b = i + 1 < c, R = i + 2 < c, I = b ? e[i + 1] : 0, D = R ? e[i + 2] : 0;
      r.push(re[l >> 2], re[(l & 3) << 4 | I >> 4]), b && r.push(re[(I & 15) << 2 | D >> 6]), R && r.push(re[D & 63]);
    }
    o.push(String.fromCharCode(...r));
  }
  return o.length === 1 ? o[0] : o.join("");
}
function Mt(e) {
  if (e.length % 4 === 1) return null;
  let n = new Uint8Array(Math.floor(e.length * 3 / 4)), o = 0, r = 0, s = 0;
  for (let c = 0; c < e.length; c++) {
    let i = e.charCodeAt(c), l = i < 128 ? Lt[i] : -1;
    if (l < 0) return null;
    r = r << 6 | l, o += 6, o >= 8 && (o -= 8, n[s++] = r >> o & 255);
  }
  return (r & (1 << o) - 1) !== 0 ? null : n;
}
function Be(e) {
  if (Ot) return Ot.encode(e);
  let n = [];
  for (let o = 0; o < e.length; o++) {
    let r = e.charCodeAt(o);
    if (r >= 55296 && r <= 56319 && o + 1 < e.length) {
      let s = e.charCodeAt(o + 1);
      s >= 56320 && s <= 57343 && (r = 65536 + (r - 55296 << 10) + (s - 56320), o++);
    }
    r >= 55296 && r <= 57343 && (r = 65533), r < 128 ? n.push(r) : r < 2048 ? n.push(192 | r >> 6, 128 | r & 63) : r < 65536 ? n.push(224 | r >> 12, 128 | r >> 6 & 63, 128 | r & 63) : n.push(240 | r >> 18, 128 | r >> 12 & 63, 128 | r >> 6 & 63, 128 | r & 63);
  }
  return Uint8Array.from(n);
}
var Hu = 2 * 6e4;
var Vu = 10 * 6e4;
var Wu = 10 * 6e4;
var qu = 512 * 1024;
var Ku = 128 * 1024;
var Gu = 64 * 1024;
var $u = 64 * 1024;
var zu = 256 * 1024;
var ju = 16 * 1024;
var Yu = 16 * 1024 * 1024;
var kr = "peer is listed online but could not be reached yet";
var Xu = `${kr} (request not sent)`;
var Zu = { reconnectBaseMs: 1e3, reconnectMaxMs: 3e4, reconnectStableResetMs: 1e4, pingIntervalMs: 2e4, pongMissLimit: 3, requestTimeoutMs: 3e4, getTokenTimeoutMs: 15e3, handshakeTimeoutMs: 15e3, transportRetryIntervalMs: Tt, transportMaxRetryAttempts: wt, transportRetryPassBudget: Pt, presenceRetryIntervalMs: 500, stalledLinkPendingMaxAgeMs: 6e4, congestionBackoffBaseMs: 5e3, congestionBackoffMaxMs: 3e4, congestionStableResetMs: 15 * 6e4, duplicateIdentityCooldownBaseMs: 5e3, duplicateIdentityCooldownMaxMs: 6e4, duplicateIdentityStreakResetMs: 5 * 6e4 };
var Ar = /* @__PURE__ */ new Set(["DESKTOP_VIDEO_BUSY", "DESKTOP_VIDEO_STOPPED", "DESKTOP_VIDEO_UNAVAILABLE"]);
var Rp = /* @__PURE__ */ new Set([...Ar, "DESKTOP_VIDEO_TIMEOUT", "DESKTOP_CAPTURE_PENDING", "DESKTOP_AUDIO_UNAVAILABLE", "DESKTOP_SCREEN_PERMISSION_REQUIRED", "DESKTOP_LOCK_SCREEN_SERVICE_REQUIRED", "DESKTOP_DISPLAY_MISSING", "DESKTOP_LEASE_EXPIRED", "DESKTOP_DISABLED", "DESKTOP_STOPPED", "DESKTOP_BUSY", "DESKTOP_UNAVAILABLE", "INVOKE_TIMEOUT", "NOT_CONNECTED", "DEVICE_OFFLINE"]);
var Sr = 2;
var Ir = 6;
var zp = 32 * 1024;
var jp = 64 * 1024;
var Yp = Sr * pe;
var Xp = Ir * pe;
var ef = 64 * 1024;
var mf = 5 * 6e4;
var yf = 30 * 6e4;
var bf = 5 * 6e4;
var Nf = 1440 * 6e4;
var rh = 600 * 1e3;
var ih = 45 * 1e3;
var oh = 12 * 1e3;
var ah = 64 * 1024 * 1024;
var lh = 48 * 1024;
var gh = 5 * 6e4;
var Uh = 32 * 1024 * 1024;
function ie(e) {
  let n = Mt(e);
  if (n === null) throw new Error("INVALID_BASE64URL");
  return n;
}
var oe = Me;
var Bt;
var Ut = null;
var Ft;
var Ht = null;
var Ue = (e) => {
  let n = globalThis.TextEncoder;
  return typeof n == "function" ? (n !== Bt && (Bt = n, Ut = new n()), Ut.encode(e)) : Be(e);
};
function Fe(e) {
  let n = globalThis.TextDecoder;
  if (typeof n == "function") return n !== Ft && (Ft = n, Ht = new n("utf-8", { fatal: true })), Ht.decode(e);
  let o = [], r = [], s = (c) => {
    let i = e[c];
    if (i === void 0 || (i & 192) !== 128) throw new Error("INVALID_UTF8");
    return i & 63;
  };
  for (let c = 0; c < e.length; ) {
    let i = e[c++], l;
    if (i < 128) l = i;
    else if (i >= 194 && i <= 223) l = (i & 31) << 6 | s(c++);
    else if (i >= 224 && i <= 239) {
      let b = s(c++), R = s(c++);
      if (l = (i & 15) << 12 | b << 6 | R, l < 2048 || l >= 55296 && l <= 57343) throw new Error("INVALID_UTF8");
    } else if (i >= 240 && i <= 244) {
      if (l = (i & 7) << 18 | s(c++) << 12 | s(c++) << 6 | s(c++), l < 65536 || l > 1114111) throw new Error("INVALID_UTF8");
    } else throw new Error("INVALID_UTF8");
    l <= 65535 ? r.push(l) : (l -= 65536, r.push(55296 | l >>> 10, 56320 | l & 1023)), r.length >= 4096 && (o.push(String.fromCharCode(...r)), r.length = 0);
  }
  return r.length && o.push(String.fromCharCode(...r)), o.join("");
}
function ry(e, n, o, r) {
  let s = r(), c = () => s.foreground() ? "active" : "background", i = (f) => s.onForeground((y) => f(y ? "active" : "background")), b = { identity: n({ op: "identity" }), random: async () => n({ op: "random" }), sign: async (f) => n({ op: "sign", text: f }) }, R = { ed25519Verify: (f, y, k) => n({ op: "verify", key: oe(f), text: Fe(y), signature: oe(k) }) === true }, I = (f) => JSON.stringify(["cindy-agent-net-lan/2", f.network, f.device, f.key, f.port, f.at, f.nonce]);
  function D(f, y, k, Vt = () => y) {
    let se = f.port, N = false, Wt = 0, u, q, He, O = /* @__PURE__ */ new Map(), Ve = (t) => {
      s?.stopLan?.(t).catch(() => {
      });
    }, P = new G(f.peers, () => u ? We(u) : false, () => {
      u && (u.generation++, u.id && s?.withdrawLan?.(u.id).catch(() => {
      }));
    }, () => {
      let t = u;
      t && (u = void 0, clearTimeout(t.delay), t.id && Ve(t.id));
    });
    function B() {
      P.pause();
    }
    function qt() {
      N || (N = true, B(), He?.remove(), q?.remove(), O.clear());
    }
    function _(t) {
      return u !== t ? false : c() === "active" ? true : (B(), false);
    }
    async function Kt(t) {
      k();
      let g = Vt();
      if (g.identity.signingKey !== y.identity.signingKey || g.identity.transportKey !== y.identity.transportKey) throw new Error("AGENT_NET_IDENTITY_CHANGED");
      let v = (await g.random()).slice(0, 16);
      if (!_(t)) return;
      let d = { v: 2, network: f.networkId, device: y.identity.deviceId, key: y.identity.transportKey, port: t.port, at: Date.now(), nonce: v }, x = { ...d, signature: await g.sign(I(d)) };
      k();
      let L = oe(Ue(JSON.stringify(x))), F = {};
      if (L.length > 1600) throw new Error("AGENT_NET_DISCOVERY_RECORD_TOO_LARGE");
      for (let m = 0; m * 200 < L.length; m++) F["b" + m] = L.slice(m * 200, (m + 1) * 200);
      return JSON.stringify(F);
    }
    async function We(t) {
      if (!_(t) || !s?.startLan) return false;
      let g = ++t.generation;
      if (t.busy) return false;
      t.busy = true;
      try {
        let v = await Kt(t);
        if (!v || !_(t) || t.generation !== g) return false;
        if (t.id) return s.updateLan ? (await s.updateLan(t.id, v), u === t && t.generation === g) : false;
        let d = await s.startLan(t.port, v);
        return _(t) ? (t.id = d, k(), P.advertising || await s.withdrawLan?.(d), u === t && t.generation === g) : (Ve(d), false);
      } catch {
        return u === t && B(), false;
      } finally {
        t.busy = false, u === t && t.generation !== g && P.advertising && We(t);
      }
    }
    function K(t = false) {
      if (!u) {
        U();
        return;
      }
      u.delay !== void 0 || !_(u) || P.sync(t);
    }
    function U() {
      if (!q || N || u || c() !== "active") return;
      let t = { port: se, generation: 0 };
      u = t;
      let g = Wt - performance.now();
      g > 0 ? t.delay = setTimeout(() => {
        t.delay = void 0, u === t && K(true);
      }, g) : K(true);
    }
    function Gt(t) {
      if (!(N || !Number.isInteger(t) || t < 1 || t > 65535)) {
        if (t === se) {
          P.waitingForPort && K(true);
          return;
        }
        se = t, B(), U();
      }
    }
    let $t = () => {
      q || N || !s?.startLan || (q = s.addListener("onLanService", (t) => {
        if (!(!u?.id || t.id !== u.id || !_(u))) try {
          if (k(), !t.txt || Object.keys(t.txt).length > 8 || !Array.isArray(t.addresses)) return;
          let g = [];
          for (let m = 0; m < 8 && t.txt["b" + m] !== void 0; m++) {
            let H = t.txt["b" + m];
            if (typeof H != "string" || !/^[A-Za-z0-9_-]{1,200}$/.test(H)) return;
            g.push(H);
          }
          let v = ie(g.join(""));
          if (v.length > 1024) return;
          let d = JSON.parse(Fe(v));
          if (Object.keys(d).length !== 8 || d.v !== 2 || d.network !== f.networkId || d.device === y.identity.deviceId || typeof d.device != "string" || typeof d.key != "string" || typeof d.signature != "string" || typeof d.nonce != "string" || !/^[A-Za-z0-9_-]{16}$/.test(d.nonce) || !Number.isSafeInteger(d.at) || Math.abs(Date.now() - d.at) > 15e3 || d.port !== t.port || !Number.isInteger(d.port) || d.port < 1 || d.port > 65535) return;
          let x = f.certificateFor(d.device);
          if (!x || x.transportKey !== d.key || x.networkId !== d.network || !R.ed25519Verify(ie(x.signingKey), Ue(I(d)), ie(d.signature))) return;
          let L = t.addresses.slice(0, 16).find((m) => typeof m == "string" && /^(10\.|127\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.|169\.254\.)/.test(m));
          if (!L) return;
          let F = d.device + ":" + d.nonce;
          for (let [m, H] of O) Date.now() - H > 15e3 && O.delete(m);
          if (O.has(F) || O.size >= 512) return;
          O.set(F, Date.now()), f.onCandidate(d.device, { address: L, port: d.port }), u && _(u) && P.answer(d.device);
        } catch {
        }
      }), He = i((t) => {
        N || (t === "active" ? U() : B());
      }), U());
    };
    function zt() {
      if (!u) {
        U();
        return;
      }
      u.delay === void 0 && _(u) && P.networkChanged();
    }
    return { start: $t, syncPeers: K, networkChanged: zt, updatePort: Gt, close: qt };
  }
  return D(e, b, o);
}

// native/portable/polyfill.ts
if (typeof globalThis.queueMicrotask !== "function") globalThis.queueMicrotask = (callback) => {
  if (typeof callback !== "function") throw new TypeError("Expected a microtask callback");
  Promise.resolve().then(() => {
    callback();
  }).catch((error) => {
    setTimeout(() => {
      throw error;
    }, 0);
  });
};
if (typeof globalThis.TextEncoder !== "function") globalThis.TextEncoder = class {
  encode(value = "") {
    const text2 = String(value), bytes = [];
    for (let i = 0; i < text2.length; i++) {
      let cp = text2.codePointAt(i);
      if (cp > 65535) i++;
      else if (cp >= 55296 && cp <= 57343) cp = 65533;
      if (cp <= 127) bytes.push(cp);
      else if (cp <= 2047) bytes.push(192 | cp >> 6, 128 | cp & 63);
      else if (cp <= 65535) bytes.push(224 | cp >> 12, 128 | cp >> 6 & 63, 128 | cp & 63);
      else bytes.push(240 | cp >> 18, 128 | cp >> 12 & 63, 128 | cp >> 6 & 63, 128 | cp & 63);
    }
    return new Uint8Array(bytes);
  }
};
if (typeof globalThis.TextDecoder !== "function") globalThis.TextDecoder = class {
  decode(input = new Uint8Array()) {
    const bytes = input instanceof ArrayBuffer ? new Uint8Array(input) : new Uint8Array(input.buffer, input.byteOffset, input.byteLength);
    return decodeURIComponent(Array.from(bytes, (c) => "%" + c.toString(16).padStart(2, "0")).join(""));
  }
};
if (typeof globalThis.performance === "undefined") globalThis.performance = { now: () => Date.now() };
if (typeof globalThis.AbortController !== "function") globalThis.AbortController = class {
  constructor() {
    __publicField(this, "signal", {
      aborted: false,
      listeners: /* @__PURE__ */ new Set(),
      addEventListener(name, fn2) {
        if (name === "abort") this.listeners.add(fn2);
      },
      removeEventListener(name, fn2) {
        this.listeners.delete(fn2);
      }
    });
  }
  abort(reason) {
    if (this.signal.aborted) return;
    this.signal.aborted = true;
    this.signal.reason = reason;
    this.signal.listeners.forEach((fn2) => fn2());
    this.signal.listeners.clear();
  }
};

// ../../packages/device-link/src/attachmentOssRef.ts
var ATTACH_OSS_SCHEME = "cindy-oss-attach";
var LEGACY_ATTACH_OSS_SCHEME = "xdt-oss-attach";
var ATTACH_OSS_PREFIX = `${ATTACH_OSS_SCHEME}://m/`;
var LEGACY_ATTACH_OSS_PREFIX = `${LEGACY_ATTACH_OSS_SCHEME}://m/`;
var SHA256_HEX_PATTERN = /^[0-9a-f]{64}$/;
function isValidAttachmentIntegrity(value) {
  return typeof value.size === "number" && Number.isSafeInteger(value.size) && value.size > 0 && typeof value.sha256 === "string" && SHA256_HEX_PATTERN.test(value.sha256);
}

// ../../packages/device-link/src/peerAttachment.ts
var OSS_ATTACHMENT_MAX_BYTES = 2 * 1024 ** 3;
function canSendPeerAttachment(caps, size) {
  return !!caps?.attachments && (size <= OSS_ATTACHMENT_MAX_BYTES || !!caps.largeAttachments);
}
var prefix = "cindy-peer-attach://";
var isPeerAttachmentRef = (value) => typeof value === "string" && value.startsWith(prefix);
function parsePeerAttachmentRef(value) {
  if (!isPeerAttachmentRef(value) || value.length > 16384) return null;
  try {
    const r = JSON.parse(
      decodeURIComponent(value.slice(prefix.length))
    );
    if (!r || !/^[a-f0-9-]{36}$/.test(r.ticket) || !isValidAttachmentIntegrity(r) || r.mimeType !== void 0 && (typeof r.mimeType !== "string" || !/^[\w.+-]+\/[\w.+-]+$/.test(r.mimeType)) || r.originalName !== void 0 && (typeof r.originalName !== "string" || r.originalName.length > 1024))
      return null;
    return {
      ticket: r.ticket,
      size: r.size,
      sha256: r.sha256,
      mimeType: r.mimeType,
      originalName: r.originalName
    };
  } catch {
    return null;
  }
}
function buildPeerAttachmentRef(value) {
  const result = prefix + encodeURIComponent(JSON.stringify(value));
  if (!parsePeerAttachmentRef(result))
    throw new Error("INVALID_PEER_ATTACHMENT");
  return result;
}
function peerAttachmentFinishTimeoutMs(size) {
  return 15e3 + Math.ceil(Math.max(0, size) / (20 * 1024 ** 2)) * 1e3;
}
var PEER_ATTACHMENT_STREAM_WINDOW = 3;
async function uploadPeerAttachment(metadata, read, invoke, check2, onProgress, stream = false, assertDeliveryCurrent) {
  let committed = false;
  check2();
  const { ticket } = await invoke({ op: "begin", ...metadata });
  if (typeof ticket !== "string" || !/^[a-f0-9-]{36}$/.test(ticket))
    throw new Error("INVALID_PEER_ATTACHMENT");
  const window = stream ? PEER_ATTACHMENT_STREAM_WINDOW : 1;
  const writeTimeoutMs = stream ? 15e3 * window : void 0;
  const inFlight = [];
  let failed = false;
  const settleOldest = async () => {
    const end = await inFlight.shift();
    onProgress?.(end);
  };
  try {
    for (let offset = 0; offset < metadata.size; offset += 1024 * 1024) {
      check2();
      const end = Math.min(offset + 1024 * 1024, metadata.size);
      const data = await read(offset, end - offset);
      check2();
      while (inFlight.length >= window || failed && inFlight.length)
        await settleOldest();
      if (assertDeliveryCurrent) check2();
      const write = (stream ? invoke({ op: "write", ticket, offset }, writeTimeoutMs, data) : invoke({ op: "write", ticket, offset, data })).then(() => end);
      write.catch(() => {
        failed = true;
      });
      inFlight.push(write);
    }
    while (inFlight.length) await settleOldest();
    check2();
    await invoke(
      { op: "finish", ticket },
      peerAttachmentFinishTimeoutMs(metadata.size)
    );
    committed = true;
    (assertDeliveryCurrent ?? check2)();
    return buildPeerAttachmentRef({ ...metadata, ticket });
  } catch (error) {
    if (!committed || !assertDeliveryCurrent)
      void invoke({ op: "cancel", ticket }).catch(() => {
      });
    throw error;
  }
}

// ../../packages/device-link/src/filePeerRuntime.ts
var RPC_BODY_MAX_BYTES = 1024 * 1024;

// ../../packages/device-link/src/filePeer.ts
var FILE_PEER_CHANNEL = "device-link:file-peer";
var FILE_PEER_START_BYTES = 128 * 1024;
var FILE_PEER_RANGE_BYTES = 1024 * 1024;
var FILE_PEER_CHUNK_BYTES = 16 * 1024;
var FILE_PEER_MAX_BYTES = 2 * 1024 * 1024 * 1024;
var FILE_PEER_IDLE_MS = 5 * 6e4;
var FILE_PEER_WRITE_BATCH_BYTES = 256 * 1024;
var FILE_PEER_STREAM_RPC_MAX_TIMEOUT_MS = 60 * 6e4;
var STREAM_RPC_MAX_PAYLOAD = 4 * 1024 * 1024;
var STREAM_RPC_MAX_BODY_BASE64 = Math.ceil(RPC_BODY_MAX_BYTES / 3) * 4;

// ../../packages/device-link-protocol/src/sharedTask.ts
var SHARED_TASK_RELAY_CAPABILITY = "shared-task-v2";
function sharedTaskDeviceId(value) {
  if (typeof value !== "string" || value.length < 1 || value.length > 128) throw new Error("Invalid sharedTask device identifier");
  return value;
}
function sharedTaskIdentifier(value) {
  if (typeof value !== "string" || !/^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$/.test(value)) throw new Error("Invalid sharedTask identifier");
  return value;
}
function endpoint(value) {
  if (!value || typeof value !== "object" || Array.isArray(value)) throw new Error("Invalid sharedTask endpoint");
  const row = value;
  if (row.role === "host" && row.memberId === void 0) return { role: "host" };
  if (row.role === "guest") return { role: "guest", memberId: sharedTaskIdentifier(row.memberId) };
  throw new Error("Invalid sharedTask endpoint");
}
function parseSharedTaskScope(value, withSource = false) {
  try {
    if (!value || typeof value !== "object" || Array.isArray(value)) return null;
    const row = value;
    const scope = { sharedTaskId: sharedTaskIdentifier(row.sharedTaskId), target: endpoint(row.target) };
    if (withSource) {
      scope.source = endpoint(row.source);
      if (scope.source.role === scope.target.role) return null;
    }
    return scope;
  } catch {
    return null;
  }
}

// ../../packages/device-link-protocol/src/providerShare.ts
var PROVIDER_SHARE_RELAY_CAPABILITY = "provider-share-v1";
function providerShareIdentifier(value) {
  if (typeof value !== "string" || !/^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$/.test(value)) throw new Error("Invalid providerShare identifier");
  return value;
}
function endpoint2(value) {
  if (!value || typeof value !== "object" || Array.isArray(value)) throw new Error("Invalid providerShare endpoint");
  const row = value;
  if (row.role === "host" && row.memberId === void 0) return { role: "host" };
  if (row.role === "guest") return { role: "guest", memberId: providerShareIdentifier(row.memberId) };
  throw new Error("Invalid providerShare endpoint");
}
function parseProviderShareScope(value, withSource = false) {
  try {
    if (!value || typeof value !== "object" || Array.isArray(value)) return null;
    const row = value;
    const scope = { shareId: providerShareIdentifier(row.shareId), target: endpoint2(row.target) };
    if (withSource) {
      scope.source = endpoint2(row.source);
      if (scope.source.role === scope.target.role) return null;
    }
    return scope;
  } catch {
    return null;
  }
}

// ../../packages/device-link-protocol/src/protocol.ts
var PROTOCOL_VERSION = 1;
var DEVICE_SHARE_RELAY_CAPABILITY = "device-share-v1";
var MAX_FRAME_BYTES = 2 * 1024 * 1024;
var WS_MAX_PAYLOAD_BYTES = 4 * 1024 * 1024;
var ROUTED_KINDS = /* @__PURE__ */ new Set([
  "link-open",
  "link-accept",
  "link-close",
  "invoke",
  "invoke-result",
  "push"
]);
var CONTROL_KINDS = /* @__PURE__ */ new Set(["link-open", "invoke"]);
var SERVER_CAPABILITY_NOTIFY = "notify";

// ../../packages/device-link/src/namedSharePeer.ts
function namedSharePeer(TAG) {
  function key2(peer) {
    return JSON.stringify([TAG, peer.shareId, peer.role, peer.role === "guest" ? peer.memberId : null, peer.deviceId]).padEnd(129, "~");
  }
  function host(shareId, deviceId) {
    return key2({ shareId: providerShareIdentifier(shareId), role: "host", deviceId: sharedTaskDeviceId(deviceId) });
  }
  function guest(shareId, memberId, deviceId) {
    return key2({ shareId: providerShareIdentifier(shareId), role: "guest", memberId: providerShareIdentifier(memberId), deviceId: sharedTaskDeviceId(deviceId) });
  }
  function parse(value) {
    if (typeof value !== "string" || value.length <= 128 || value.length > 2048) return null;
    try {
      const parts = JSON.parse(value.replace(/~+$/, ""));
      if (!Array.isArray(parts) || parts.length !== 5 || parts[0] !== TAG) return null;
      const [, share, role, member, device] = parts;
      const shareId = providerShareIdentifier(share);
      const deviceId = sharedTaskDeviceId(device);
      let peer;
      if (role === "host" && member === null) peer = { shareId, role, deviceId };
      else if (role === "guest") peer = { shareId, role, deviceId, memberId: providerShareIdentifier(member) };
      else return null;
      return key2(peer) === value ? peer : null;
    } catch {
      return null;
    }
  }
  function isPeer(value) {
    return parse(value) !== null;
  }
  return { host, guest, parse, isPeer };
}

// ../../packages/device-link/src/deviceSharePeer.ts
var {
  host: deviceShareHostPeer,
  guest: deviceShareGuestPeer,
  parse: parseDeviceSharePeer,
  isPeer: isDeviceSharePeer
} = namedSharePeer("device-share");

// ../../packages/device-link/src/providerSharePeer.ts
var {
  host: providerShareHostPeer,
  guest: providerShareGuestPeer,
  parse: parseProviderSharePeer,
  isPeer: isProviderSharePeer
} = namedSharePeer("provider-share");

// ../../packages/device-link/src/sharedTaskPeer.ts
function key(peer) {
  return JSON.stringify([peer.sharedTaskId, peer.role, peer.role === "guest" ? peer.memberId : null, peer.deviceId]).padEnd(129, "~");
}
function sharedTaskHostPeer(sharedTaskId, deviceId) {
  return key({ sharedTaskId: sharedTaskIdentifier(sharedTaskId), role: "host", deviceId: sharedTaskDeviceId(deviceId) });
}
function sharedTaskGuestPeer(sharedTaskId, memberId, deviceId) {
  return key({ sharedTaskId: sharedTaskIdentifier(sharedTaskId), role: "guest", memberId: sharedTaskIdentifier(memberId), deviceId: sharedTaskDeviceId(deviceId) });
}
function parseSharedTaskPeer(value) {
  if (typeof value !== "string" || value.length <= 128 || value.length > 2048) return null;
  try {
    const parts = JSON.parse(value.replace(/~+$/, ""));
    if (!Array.isArray(parts) || parts.length !== 4) return null;
    const [task, role, member, device] = parts;
    const sharedTaskId = sharedTaskIdentifier(task);
    const deviceId = sharedTaskDeviceId(device);
    let peer;
    if (role === "host" && member === null) peer = { sharedTaskId, role, deviceId };
    else if (role === "guest") peer = { sharedTaskId, role, deviceId, memberId: sharedTaskIdentifier(member) };
    else return null;
    return key(peer) === value ? peer : null;
  } catch {
    return null;
  }
}
function isSharedTaskPeer(value) {
  return parseSharedTaskPeer(value) !== null;
}

// ../../packages/device-link/src/protocol.ts
function isScopedPeer(value) {
  return isSharedTaskPeer(value) || isProviderSharePeer(value) || isDeviceSharePeer(value);
}

// ../../packages/device-link/src/sessionDeletion.ts
var SESSION_DELETE_STATUS_CHANNEL = "local-db:sessions:delete-status:v1";

// ../../packages/device-link/src/composerDraft.ts
var COMPOSER_DRAFT_GET_CHANNEL = "maker:composer-draft:get";
var COMPOSER_DRAFT_LIST_CHANNEL = "maker:composer-draft:list";
var COMPOSER_DRAFT_MUTATE_CHANNEL = "maker:composer-draft:mutate";
var COMPOSER_DRAFT_MAX_TEXT_BYTES = 512 * 1024;
var COMPOSER_DRAFT_MAX_ANNOTATION_BYTES = 512 * 1024;
var COMPOSER_DRAFT_MAX_BROWSER_COMMENTS_BYTES = 512 * 1024;
var COMPOSER_DRAFT_TTL_MS = 30 * 24 * 60 * 60 * 1e3;
var COMPOSER_DRAFT_ATTACHMENT_PREUPLOAD_MAX_BYTES = 20 * 1024 * 1024;
var COMPOSER_DRAFT_MUTATE_TIMEOUT_MS = 3e4;
var COMPOSER_DRAFT_UNSUPPORTED_PEER_TTL_MS = 15 * 6e4;

// ../../packages/device-link/src/machineStatus.ts
var MACHINE_STATUS_CHANNEL = "maker:machine:status";

// ../../packages/device-link/src/agentNetSwitch.ts
var AGENT_NET_SWITCH_CHANNEL = "device-link:agent-net-switch:v1";
var AGENT_NET_SWITCH_TIMEOUT_MS = 15e3;

// ../../packages/device-link/src/sshAccess.ts
var SSH_ACCESS_CHANNEL = "device-link:ssh-access:v1";
var SSH_ACCESS_MAX_KEY_TEXT_CHARS = 4096;
var KEY_A = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJfYPtO9L0UmsOJcs+BJ3iMNHFGtQIONiQHLRdZfuvr7";
var KEY_B = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMaGP9ZBWsUOAER5H5Zf4eYmzMBURk1Zj2heBDSMKSOi";
var ENDPOINT = {
  user: "ubuntu",
  port: 22,
  addresses: [{ kind: "public", host: "203.0.113.7" }, { kind: "lan", host: "10.0.0.5" }, { kind: "mdns", host: "studio.local" }],
  hostKeys: [KEY_B]
};
var SSH_ACCESS_EXAMPLES = {
  publicKey: {
    valid: [
      { input: KEY_A, expected: { publicKey: KEY_A, comment: null } },
      { input: `${KEY_A} dash@laptop
`, expected: { publicKey: KEY_A, comment: "dash@laptop" } },
      { input: `  ${KEY_B}	work key  `, expected: { publicKey: KEY_B, comment: "work key" } }
    ],
    invalid: [
      "",
      `from="10.0.0.1" ${KEY_A}`,
      `command="/bin/true" ${KEY_A}`,
      `${KEY_A}
${KEY_B}`,
      `${KEY_A}\r
\r
`,
      `${KEY_A} bad\0comment`,
      "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAAAgQDP863DXU2kt+JxGl4OIGkm5niIiGGWywhJGTjR7FoN",
      "sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAIJfYPtO9L0UmsOJcs+BJ3iMNHFGtQIONiQHLRdZfuvr7",
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJfYPtO9L0UmsOJcs+BJ3iMNHFGtQIONiQHLRdZfuvr",
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJfYPtO9L0UmsOJcs+BJ3iMNHFGtQIONiQHLRdZfuvr7==",
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAQJfYPtO9L0UmsOJcs+BJ3iMNHFGtQIONiQHLRdZfuvr7",
      `${KEY_A} ${"x".repeat(SSH_ACCESS_MAX_KEY_TEXT_CHARS)}`
    ]
  },
  request: {
    valid: [
      { input: { action: "status" }, expected: { action: "status" } },
      { input: { action: "status", future: true }, expected: { action: "status" } },
      { input: { action: "enroll", requestId: "enroll-0001", publicKey: KEY_A }, expected: { action: "enroll", requestId: "enroll-0001", publicKey: KEY_A } },
      { input: { action: "withdraw", requestId: "withdraw_0001" }, expected: { action: "withdraw", requestId: "withdraw_0001" } }
    ],
    invalid: [
      null,
      [],
      { action: "unknown" },
      { action: "enroll", requestId: "short", publicKey: KEY_A },
      { action: "enroll", requestId: "enroll-0001", publicKey: `${KEY_A} comment` },
      { action: "enroll", requestId: "enroll-0001", publicKey: `${KEY_A}
` },
      { action: "enroll", requestId: "enroll-0001", publicKey: `no-pty ${KEY_A}` },
      { action: "enroll", requestId: "enroll-0001" },
      { action: "withdraw", requestId: "has space 0001" },
      { action: "withdraw" }
    ]
  },
  status: {
    valid: [
      {
        input: { version: 1, enabled: true, blocked: null, authorized: true, revision: 42, endpoint: ENDPOINT },
        expected: { version: 1, enabled: true, blocked: null, authorized: true, revision: 42, endpoint: ENDPOINT }
      },
      {
        input: {
          version: 2,
          enabled: true,
          blocked: "NEW_REASON",
          authorized: false,
          revision: 0,
          extra: { a: 1 },
          endpoint: { ...ENDPOINT, addresses: [{ kind: "relay", host: "r.example.com" }, { kind: "lan", host: "fd00::5" }] }
        },
        expected: {
          version: 2,
          enabled: true,
          blocked: "UNKNOWN",
          authorized: false,
          revision: 0,
          endpoint: { ...ENDPOINT, addresses: [{ kind: "lan", host: "fd00::5" }] }
        }
      },
      {
        input: {
          version: 1,
          enabled: true,
          blocked: null,
          authorized: true,
          revision: 7,
          endpoint: { ...ENDPOINT, addresses: [{ kind: "lan", host: "a.local\nProxyCommand evil" }], hostKeys: [`${KEY_A}
Host *`] }
        },
        expected: {
          version: 1,
          enabled: true,
          blocked: null,
          authorized: true,
          revision: 7,
          endpoint: { ...ENDPOINT, addresses: [], hostKeys: [] }
        }
      },
      {
        input: { version: 1, enabled: true, blocked: null, authorized: true, revision: 8, endpoint: { ...ENDPOINT, user: "root\nHost *" } },
        expected: { version: 1, enabled: true, blocked: null, authorized: true, revision: 8, endpoint: null }
      },
      {
        input: { version: 1, enabled: false, blocked: "PLATFORM_UNSUPPORTED", authorized: false, revision: 3, endpoint: null },
        expected: { version: 1, enabled: false, blocked: "PLATFORM_UNSUPPORTED", authorized: false, revision: 3, endpoint: null }
      },
      {
        input: { version: 1, enabled: true, blocked: null, authorized: true, revision: 11, endpoint: ENDPOINT, transports: ["quic", "tunnel", "tunnel"] },
        expected: { version: 1, enabled: true, blocked: null, authorized: true, revision: 11, endpoint: ENDPOINT, transports: ["tunnel"] }
      },
      {
        input: { version: 1, enabled: true, blocked: null, authorized: true, revision: 12, endpoint: ENDPOINT, transports: "tunnel" },
        expected: { version: 1, enabled: true, blocked: null, authorized: true, revision: 12, endpoint: ENDPOINT }
      }
    ],
    invalid: [
      null,
      { enabled: "yes", blocked: null, authorized: true, revision: 1, endpoint: null },
      { enabled: true, blocked: null, authorized: true, revision: -1, endpoint: null },
      { enabled: true, blocked: null, authorized: true, revision: 1.5, endpoint: null },
      { enabled: true, blocked: null, revision: 1, endpoint: null }
    ]
  },
  announce: {
    valid: [
      { input: { version: 1, enabled: true, revision: 9, authorized: false }, expected: { version: 1, enabled: true, revision: 9, authorized: false } },
      { input: { enabled: false, revision: 0, authorized: false, extra: "x" }, expected: { version: 1, enabled: false, revision: 0, authorized: false } }
    ],
    invalid: [null, { enabled: true, revision: "9", authorized: false }, { enabled: true, revision: 9 }]
  }
};

// ../../packages/device-link/src/sshTunnel.ts
var SSH_TUNNEL_CHANNEL = "device-link:ssh-tunnel:v1";
var SSH_TUNNEL_MAX_CHUNK_BYTES = 32 * 1024;
var MAX_CHUNK_CHARS = Math.ceil(SSH_TUNNEL_MAX_CHUNK_BYTES / 3) * 4;
var ID = "tunnel_0123456789abcdef";
var FULL_CHUNK = "A".repeat(MAX_CHUNK_CHARS - 4) + "AAA=";
var SSH_TUNNEL_EXAMPLES = {
  request: {
    valid: [
      { input: { action: "open", tunnelId: ID }, expected: { action: "open", tunnelId: ID } },
      { input: { action: "open", tunnelId: ID, future: 1 }, expected: { action: "open", tunnelId: ID } },
      { input: { action: "write", tunnelId: ID, seq: 0, data: "U1NILTIuMC0=" }, expected: { action: "write", tunnelId: ID, seq: 0, data: "U1NILTIuMC0=" } },
      { input: { action: "write", tunnelId: ID, seq: 7, data: "AA==" }, expected: { action: "write", tunnelId: ID, seq: 7, data: "AA==" } },
      { input: { action: "read", tunnelId: ID, offset: 0 }, expected: { action: "read", tunnelId: ID, offset: 0 } },
      { input: { action: "read", tunnelId: ID, offset: 65536 }, expected: { action: "read", tunnelId: ID, offset: 65536 } },
      { input: { action: "close", tunnelId: ID }, expected: { action: "close", tunnelId: ID } }
    ],
    invalid: [
      null,
      [],
      { action: "open" },
      { action: "open", tunnelId: "short" },
      { action: "open", tunnelId: `${ID}/../x` },
      { action: "connect", tunnelId: ID, host: "10.0.0.5", port: 22 },
      { action: "write", tunnelId: ID, seq: 0, data: "" },
      { action: "write", tunnelId: ID, seq: -1, data: "AA==" },
      { action: "write", tunnelId: ID, seq: 1.5, data: "AA==" },
      { action: "write", tunnelId: ID, seq: 0, data: "AA=" },
      { action: "write", tunnelId: ID, seq: 0, data: "A\nA=" },
      { action: "write", tunnelId: ID, seq: 0, data: `${FULL_CHUNK}AAAA` },
      { action: "write", tunnelId: ID, seq: 0 },
      { action: "read", tunnelId: ID },
      { action: "read", tunnelId: ID, offset: "0" }
    ]
  },
  readReply: {
    valid: [
      { offset: 0, input: { offset: 0, data: "", eof: false }, expected: { offset: 0, data: "", eof: false } },
      { offset: 9, input: { offset: 9, data: FULL_CHUNK, eof: true, extra: 1 }, expected: { offset: 9, data: FULL_CHUNK, eof: true } }
    ],
    invalid: [
      { offset: 0, input: null },
      { offset: 0, input: { offset: 4, data: "", eof: false } },
      { offset: 0, input: { offset: 0, data: "", eof: "no" } },
      { offset: 0, input: { offset: 0, data: `${FULL_CHUNK}AAAA`, eof: false } }
    ]
  }
};

// ../../packages/device-link/src/webTunnel.ts
var WEB_TUNNEL_CHANNEL = "device-link:web-tunnel:v1";
var WEB_TUNNEL_MAX_CHUNK_BYTES = 32 * 1024;
var WEB_TUNNEL_IDLE_MS = 30 * 6e4;

// ../../packages/device-link/src/peerAppUpdate.ts
var PEER_APP_UPDATE_CHANNEL = "device-link:peer-app-update:v1";
var PEER_APP_UPDATE_TIMEOUT_MS = 2e4;

// ../../packages/device-link/src/deviceRemoteSettings.ts
var DEVICE_REMOTE_SETTINGS_CHANNEL = "device-link:remote-settings:v1";
var DEVICE_REMOTE_SETTINGS_TIMEOUT_MS = 3e4;

// ../../packages/device-link/src/wol.ts
var WOL_WAKE_CHANNEL = "device-link:wol:wake:v1";
var WOL_WAKE_TIMEOUT_MS = 15e3;
var WOL_PEER_VERDICT_TTL_MS = 15 * 6e4;

// ../../packages/device-link/src/voiceCall.ts
var DL_VOICE_CALL_CHANNEL = "device-link:voice:call";

// ../../packages/device-link/src/remoteTerminal.ts
var DL_REMOTE_TERMINAL_CHANNEL = "device-link:remote-terminal:v1";
var REMOTE_TERMINAL_MAX_INPUT_BYTES = 16 * 1024;
var REMOTE_TERMINAL_MAX_PUSH_BYTES = 8 * 1024;
var REMOTE_TERMINAL_PENDING_MAX_BYTES = 32 * 1024;
var REMOTE_TERMINAL_RING_MAX_BYTES = 128 * 1024;
var REMOTE_TERMINAL_IDLE_TIMEOUT_MS = 10 * 6e4;

// ../../packages/device-link/src/providerGroup.ts
var PROVIDER_GROUP_REMOTE_CHANNEL = "provider-group:remote";
var PROVIDER_GROUP_CHANGED_CHANNEL = "provider-group:changed";

// ../../packages/device-link/src/remoteAgent.ts
var REMOTE_AGENT_CHANNEL = "maker:remote-agent:v1";
var REMOTE_AGENT_KINDS = ["claude-code", "codex", "pi"];
var REMOTE_AGENT_PLUGIN_ENGINE_KIND = "acp";
var REMOTE_AGENT_ENGINE_KINDS = [...REMOTE_AGENT_KINDS, REMOTE_AGENT_PLUGIN_ENGINE_KIND];
var REMOTE_AGENT_UPLOAD_CHUNK_BYTES = 512 * 1024;
var REMOTE_AGENT_MAX_PAYLOAD_BYTES = 64 * 1024 * 1024;
var REMOTE_AGENT_MAX_UPLOAD_CHUNKS = REMOTE_AGENT_MAX_PAYLOAD_BYTES / REMOTE_AGENT_UPLOAD_CHUNK_BYTES;
var REMOTE_AGENT_MAX_INLINE_PAYLOAD_CHARS = 1024 * 1024;
var REMOTE_AGENT_READ_MAX_BYTES = 512 * 1024;
var REMOTE_AGENT_POLL_MAX_BYTES = 1536 * 1024;
var REMOTE_AGENT_POLL_MIN_BYTES = 64 * 1024;
var REMOTE_NATIVE_DECISION_MAX_STATE_BYTES = 768 * 1024;
var REMOTE_AGENT_MAX_PUSH_CHARS = 3 * 1024 * 1024;
var READ_RESULT_ACCEPT_BYTES = 2 * 1024 * 1024;

// ../../packages/device-link/src/orcaRemoteWorker.ts
var ORCA_REMOTE_WORKER_CAPS_CHANNEL = "maker:orca:remote-worker:caps";
var ORCA_REMOTE_WORKER_MODELS_CHANNEL = "maker:orca:remote-worker:models";
var ORCA_REMOTE_WORKER_OPEN_CHANNEL = "maker:orca:remote-worker:open";
var ORCA_REMOTE_WORKER_WORKTREE_CHANNEL = "maker:orca:remote-worker:worktree:v1";
var ORCA_REMOTE_WORKER_ARCHIVE_CHANNEL = "maker:orca:remote-worker:archive";
var ORCA_REMOTE_WORKER_RELEASE_CHANNEL = "maker:orca:remote-worker:release";
var ORCA_REMOTE_WORKER_BRIDGE_CHANNEL = "maker:orca:remote-worker:bridge";
var ORCA_EXECUTION_DEVICES_CHANNEL = "maker:orca:execution-devices";
var ORCA_REMOTE_WORKER_OPEN_TIMEOUT_MS = 6e4;

// ../../packages/device-link/src/taskMigration.ts
var TASK_MIGRATION_CHANNEL = "maker:task-copy";
var TASK_MIGRATION_ESTIMATE_TIMEOUT_MS = 3 * 6e4;
var TASK_MIGRATION_RECEIVE_TIMEOUT_MS = 30 * 6e4;

// ../../packages/device-link/src/setupSnapshot.ts
var SETUP_SNAPSHOT_CHANNEL = "maker:setup-snapshot";
var SETUP_SNAPSHOT_TIMEOUT_MS = 6e4;
var SETUP_SNAPSHOT_LIMITS = {
  settingsGroups: 64,
  settingsGroupBytes: 64 * 1024,
  rendererPrefs: 128,
  rendererPrefBytes: 64 * 1024,
  plugins: 300,
  pluginSources: 32,
  skills: 500,
  mcpServers: 100,
  providers: 64,
  providerBytes: 128 * 1024,
  builtinTools: 64,
  hints: 64,
  sshHosts: 200
};

// ../../packages/device-link/src/setupTransfer.ts
var SETUP_TRANSFER_CHANNEL = "maker:setup-transfer";
var SETUP_TRANSFER_SKILL_CHUNK_BYTES = 700 * 1024;
var SETUP_TRANSFER_SKILL_MAX_BYTES = 10 * 1024 * 1024;
var SETUP_TRANSFER_TIMEOUT_MS = 5 * 6e4;
var SETUP_TRANSFER_CONFIRM_MS = 2 * 6e4;
var MAX_SKILL_CHUNK_BASE64_LEN = Math.ceil(SETUP_TRANSFER_SKILL_CHUNK_BYTES / 3) * 4;

// ../../packages/device-link/src/companionCloud.ts
var COMPANION_CLOUD_CAPS_CHANNEL = "maker:companion-cloud:caps";
var COMPANION_CLOUD_LEGACY_SKILL_MAX_BODY_BYTES = 64 * 1024;
var COMPANION_LIVE_CHANNEL = "maker:companion-live:read";
var COMPANION_CLOUD_TARGETS_CHANNEL = "maker:companion-cloud:targets";
var COMPANION_CLOUD_HAND_OVER_CHANNEL = "maker:companion-cloud:hand-over";
var COMPANION_CLOUD_HAND_OVER_TIMEOUT_MS = 7 * 6e4;
var COMPANION_CLOUD_FLUSH_CHANNEL = "maker:companion-cloud:flush";

// ../../packages/device-link/src/remoteResources.ts
var REMOTE_RESOURCE_MANIFEST_CHANNEL = "maker:remote-resources:manifest";
var REMOTE_RESOURCE_LIST_CHANNEL = "maker:remote-resources:list";
var REMOTE_RESOURCE_GET_CHANNEL = "maker:remote-resources:get";
var REMOTE_RESOURCE_INVOKE_CHANNEL = "maker:remote-resources:invoke";
var REMOTE_RESOURCE_CHANNELS = [
  REMOTE_RESOURCE_MANIFEST_CHANNEL,
  REMOTE_RESOURCE_LIST_CHANNEL,
  REMOTE_RESOURCE_GET_CHANNEL,
  REMOTE_RESOURCE_INVOKE_CHANNEL
];
var MAX_ACTION_INPUT_BYTES = 64 * 1024;

// ../../packages/device-link/src/topics.ts
var TASK_ACTIVITY_SNAPSHOT = "agent-island:task-activity";
var PLUGIN_ENGINES_CHANGED_CHANNEL = "maker:plugin-engines:changed";
var CONTROLLED_PLUGIN_ENGINES_CHANGED_CHANNEL = "maker:controlled-plugin-engines:changed";

// ../../packages/device-link/src/remoteDesktopIce.ts
var REMOTE_DESKTOP_ICE_CONFIG_TIMEOUT_MS = 8e3;
var REMOTE_DESKTOP_OFFER_BUDGET = {
  captureReadyMs: 1e4,
  platformStatusMs: 8e3,
  platformHandshakeMs: 13e3,
  sourcesMs: 5e3,
  hostMs: 18e3
};
var REMOTE_DESKTOP_INVOKE_MS = REMOTE_DESKTOP_OFFER_BUDGET.captureReadyMs + REMOTE_DESKTOP_OFFER_BUDGET.platformStatusMs + REMOTE_DESKTOP_OFFER_BUDGET.platformHandshakeMs + REMOTE_DESKTOP_OFFER_BUDGET.sourcesMs + REMOTE_DESKTOP_OFFER_BUDGET.hostMs + 5e3;
var REMOTE_DESKTOP_NETWORK = {
  iceConfigMs: REMOTE_DESKTOP_ICE_CONFIG_TIMEOUT_MS,
  iceConfigBridgeMs: 500,
  maxCandidates: 128,
  batchSize: 16,
  pollMs: 250,
  exchangeMs: 3e4,
  disconnectedMs: 5e3,
  answerMs: REMOTE_DESKTOP_INVOKE_MS + 2e3,
  connectMs: 15e3,
  autoDirectConnectMs: 6e3,
  legacyGatherMs: 5e3,
  stableMs: 3e4,
  retryMs: [1e3, 3e3, 8e3]
};

// ../../packages/device-link/src/aiVirtualDisplay.ts
var AI_VIRTUAL_DISPLAY_CHANNEL = "device-link:ai-virtual-display:v1";
var AI_VIRTUAL_DISPLAY_TIMEOUT_MS = 15e3;

// ../../packages/device-link/src/remotePluginCall.ts
var REMOTE_PLUGIN_CALL_INVOKE_CHANNEL = "maker:remote-plugin:v1";

// ../../packages/device-link/src/allowlist.ts
var DL_SUBSCRIBE_CHANNEL = "device-link:subscribe";
var DL_UNSUBSCRIBE_CHANNEL = "device-link:unsubscribe";
var DL_HISTORY_MESSAGES_CHANNEL = "local-db:history:messages";
var DL_HISTORY_QUERY_CHANNEL = "local-db:history:query";
var DL_SESSION_HANDOFF_CHANNEL = "maker:session:handoff";
var DL_SESSION_REFERENCE_CAPABILITY_CHANNEL = "maker:input:session-reference-capability";
var DL_MEDIA_FETCH_CHANNEL = "device-link:media:fetch";
var DL_USAGE_WIDGET_SNAPSHOT_CHANNEL = "device-link:usage-widget:snapshot:v1";
var DL_VOICE_TRANSCRIBE_CHANNEL = "device-link:voice:transcribe";
var DL_VOICE_CREDENTIAL_SYNC_CHANNEL = "device-link:voice:credential-sync";
var DL_TELEGRAM_STATUS_CHANNEL = "device-link:telegram:status";
var DL_TELEGRAM_SET_ONLINE_CHANNEL = "device-link:telegram:set-online";
var DL_VOICE_DICTIONARY_LEARNING_CHANNEL = "device-link:voice:dictionary-learning";
var DL_VOICE_DICTIONARY_GET_CHANNEL = "device-link:voice:dictionary:get";
var DL_VOICE_DICTIONARY_MUTATE_CHANNEL = "device-link:voice:dictionary:mutate";
var CREATE_SESSION_AND_ENQUEUE_CHANNEL = "maker:session:create-and-enqueue";
var CORE_INVOKE_CHANNELS = [
  "maker:create-session",
  CREATE_SESSION_AND_ENQUEUE_CHANNEL,
  "maker:close-session",
  "maker:abort-session",
  "maker:send",
  "maker:mcp-apps:v1",
  "maker:answer-plugin-call:v1",
  DL_SESSION_HANDOFF_CHANNEL,
  "maker:steer",
  "maker:session:prewarm",
  "maker:list-active",
  "maker:any-session-in-turn",
  "maker:session-in-turn",
  "maker:review:start",
  DL_SESSION_REFERENCE_CAPABILITY_CHANNEL,
  "maker:input:get-projection",
  "maker:input:enqueue",
  "maker:input:compact",
  "maker:compact-session",
  "maker:input:steer",
  "maker:input:stop",
  "maker:input:resume",
  "maker:images:retry",
  "maker:input:retry-last-error",
  "maker:input:clear-error",
  "maker:input:cancel-usage-limit-wait",
  "maker:input:remove",
  "maker:input:update-text",
  "maker:input:update-content",
  "maker:input:move",
  "maker:input:set-expanded",
  "maker:input:set-interaction-lock",
  "maker:input:set-edit-lock",
  "maker:input:set-hold",
  "maker:input:clear-session",
  "maker:persist-turn-error-deferred",
  "maker:resolve-interaction",
  "maker:get-pending-interactions",
  "maker:set-model",
  "maker:switch-session-agent",
  "maker:get-session-agent-switch-intent",
  "maker:set-effort",
  "maker:set-permission-mode",
  "maker:set-fast-mode",
  "maker:set-thinking-enabled",
  "maker:set-plan-mode",
  "maker:set-context-window-budget",
  "maker:get-context-window-bounds",
  "maker:model-context-limit:get",
  "maker:set-extra-dirs",
  "maker:set-writable-dirs",
  "maker:get-session-tree",
  "maker:navigate-session-tree",
  "maker:set-session-model-pref",
  "model-groups:get",
  "model-groups:resolve",
  "model-groups:commit",
  "model-groups:bind-session",
  "model-groups:unbind-session",
  "model-groups:get-session-binding",
  "model-groups:switch-offer",
  "model-groups:route-note",
  "maker:get-capabilities",
  "maker:list-available-agents",
  "maker:list-plugin-engines",
  "maker:refresh-plugin-engines",
  "maker:get-plugin-engine-usage",
  "maker:get-new-maker-defaults",
  COMPOSER_DRAFT_GET_CHANNEL,
  COMPOSER_DRAFT_LIST_CHANNEL,
  COMPOSER_DRAFT_MUTATE_CHANNEL,
  "maker:model-favorites:get",
  "maker:model-favorites:apply",
  "maker:worker-roles:get",
  "maker:worker-roles:apply",
  "maker:worker-permission-preference",
  "maker:apply-new-maker-draft-pref",
  "maker:apply-new-maker-worktree-pref",
  "maker:get-new-maker-worktree-branch-pref",
  "maker:apply-new-maker-worktree-branch-pref",
  "sidebar-settings:get-project-order",
  "sidebar-settings:apply-project-order",
  "sidebar-settings:get-project-aliases",
  "sidebar-settings:set-project-info",
  "sidebar-settings:list-project-imports",
  "sidebar-settings:cancel-project-import",
  "sidebar-settings:dismiss-project-import",
  "sidebar-settings:get-project-icon-image",
  "sidebar-settings:get-project-auto-icon",
  "maker:provider:list",
  "maker:provider:models-auto-refresh",
  "maker:provider-share:received-catalogs",
  "maker:model-catalog:read",
  "maker:git-safety:get",
  "git-context:get-for-session",
  "git-context:pr-refs:list",
  "git-context:pr-refs:list-all",
  "git-context:pr-refs:manage",
  "git-context:pr-status",
  "git-context:mr-status",
  "git-context:github-read",
  ...REMOTE_RESOURCE_CHANNELS,
  "maker:settings:navigate",
  "local-db:sessions:list",
  "local-db:task-tags:execute",
  "local-db:sessions:get",
  SESSION_DELETE_STATUS_CHANNEL,
  "local-db:sessions:get-many",
  "local-db:conversations:search",
  DL_HISTORY_MESSAGES_CHANNEL,
  DL_HISTORY_QUERY_CHANNEL,
  "local-db:messages:list",
  "local-db:messages:view",
  "local-db:messages:work-details",
  "local-db:messages:view-intent",
  "local-db:messages:around",
  "local-db:messages:around-client-id",
  "local-db:messages:nav-index",
  "local-db:messages:estimatedSessionValue",
  "local-db:recent-workdirs:list",
  "local-db:project-aliases:list",
  "local-db:recent-workdirs:remove",
  "local-db:sessions:patch-meta",
  "local-db:sessions:project-archive",
  "local-db:sessions:discard-unused",
  "local-db:sessions:interrupted-pending",
  "local-db:sessions:ack-interrupted",
  "local-db:messages:dismiss-error",
  "maker:message:delete",
  DL_SUBSCRIBE_CHANNEL,
  DL_UNSUBSCRIBE_CHANNEL,
  DL_MEDIA_FETCH_CHANNEL,
  FILE_PEER_CHANNEL,
  TASK_MIGRATION_CHANNEL,
  SETUP_SNAPSHOT_CHANNEL,
  SETUP_TRANSFER_CHANNEL,
  AGENT_NET_SWITCH_CHANNEL,
  SSH_ACCESS_CHANNEL,
  SSH_TUNNEL_CHANNEL,
  WEB_TUNNEL_CHANNEL,
  PEER_APP_UPDATE_CHANNEL,
  DEVICE_REMOTE_SETTINGS_CHANNEL,
  WOL_WAKE_CHANNEL,
  REMOTE_AGENT_CHANNEL,
  PROVIDER_GROUP_REMOTE_CHANNEL,
  DL_VOICE_TRANSCRIBE_CHANNEL,
  DL_VOICE_CREDENTIAL_SYNC_CHANNEL,
  DL_VOICE_DICTIONARY_LEARNING_CHANNEL,
  DL_VOICE_DICTIONARY_GET_CHANNEL,
  DL_VOICE_DICTIONARY_MUTATE_CHANNEL,
  DL_VOICE_CALL_CHANNEL,
  DL_REMOTE_TERMINAL_CHANNEL
];
var EXTENDED_INVOKE_CHANNELS = [
  "maker:schedule:list",
  "maker:schedule:get",
  "maker:schedule:create",
  "maker:schedule:update",
  "maker:schedule:delete",
  "maker:schedule:pause",
  "maker:schedule:resume",
  "maker:schedule:run-now",
  "maker:schedule:list-runs",
  "maker:schedule:list-sidebar-index-runs",
  "maker:schedule:list-cost-summaries",
  "maker:schedule:delete-run",
  "maker:schedule:get-runtime-state",
  "maker:schedule:get-inflight-count",
  "maker:schedule:get-unread-count",
  "maker:schedule:mark-run-read",
  "maker:schedule:mark-all-runs-read",
  "maker:schedule:mark-schedule-runs-read",
  "maker:schedule:list-templates",
  "maker:schedule:create-from-template",
  "maker:schedule:script-capability-status",
  "maker:schedule:webhook-status",
  "maker:schedule:webhook-receiver",
  "maker:schedule:webhook-account",
  "maker:schedule:webhook-release",
  "maker:schedule:webhook-restore",
  "notification:clear-session-attention",
  "notification:mark-session-unread",
  TASK_ACTIVITY_SNAPSHOT,
  "agent-island:completion-action",
  "maker:project-automation:reconcile",
  "maker:project-automation:pending-imports",
  "maker:project-automation:list-consents",
  "maker:project-automation:revoke-consent",
  "maker:project-automation:upsert-schedule",
  "maker:project-automation:remove-schedule",
  "maker:worker:create",
  "maker:worker:project-context",
  "maker:worker:dispatch-ui-assignment",
  "maker:worker:list",
  "maker:worker:switch-focus",
  "maker:worker:idle",
  "maker:worker:acknowledge-done",
  "maker:worker:archive",
  "maker:worker:update",
  "maker:team:end",
  "maker:session:enable-orca",
  "maker:session:disable-orca",
  "maker:mark-orca-role",
  "maker:collaboration-settings:get",
  "local-db:orca-workflows:get-by-lead",
  "local-db:orca-workflows:get-by-worker-session",
  "local-db:orca-workflows:list-workers-by-lead",
  ORCA_REMOTE_WORKER_CAPS_CHANNEL,
  ORCA_REMOTE_WORKER_BRIDGE_CHANNEL,
  ORCA_REMOTE_WORKER_MODELS_CHANNEL,
  ORCA_REMOTE_WORKER_WORKTREE_CHANNEL,
  ORCA_REMOTE_WORKER_OPEN_CHANNEL,
  ORCA_REMOTE_WORKER_ARCHIVE_CHANNEL,
  ORCA_REMOTE_WORKER_RELEASE_CHANNEL,
  ORCA_EXECUTION_DEVICES_CHANNEL,
  REMOTE_PLUGIN_CALL_INVOKE_CHANNEL,
  MACHINE_STATUS_CHANNEL,
  COMPANION_CLOUD_CAPS_CHANNEL,
  COMPANION_LIVE_CHANNEL,
  COMPANION_CLOUD_TARGETS_CHANNEL,
  COMPANION_CLOUD_HAND_OVER_CHANNEL,
  COMPANION_CLOUD_FLUSH_CHANNEL,
  "maker:rewind:preview",
  "maker:rewind:commit",
  "maker:turn-change-set:apply",
  "maker:fork",
  "maker:side-chat:v1",
  "maker:side-chat:list:v1",
  "maker:fork-strip-encrypted",
  "maker:generate-title",
  "maker:regenerate-title",
  "maker:predict-prompt",
  "maker:get-context-usage",
  "maker:get-workflow-progress",
  "maker:background-task:output-tail",
  "maker:session-background-tasks:list",
  "maker:session-background-activity",
  "maker:agent-task:stop",
  "maker:session-background-tasks:stop",
  "local-db:subagent-runs:list",
  "local-db:subagent-runs:detail",
  "local-db:subagent-runs:transcript",
  "maker:pi-subagent:control",
  "maker:goal:set",
  "maker:goal:clear",
  "maker:goal:get-status",
  "maker:goal:pause",
  "maker:goal:resume",
  "maker:goal:update",
  "maker:agent:status",
  "maker:agent:binary-version",
  "maker:auth:get-state",
  "maker:usage:today",
  "maker:usage:account",
  "maker:usage:codex-rate-limits",
  "maker:subscription-accounts",
  "maker:subscription-pool:quota",
  "maker:usage:codex-rate-limit-reset",
  "maker:usage:codex-reset-auto-use",
  DL_USAGE_WIDGET_SNAPSHOT_CHANNEL,
  "maker:usage:claude-subscription",
  "maker:usage:xai-subscription",
  "maker:usage:zhipu-coding-plan",
  "maker:usage:kimi-coding",
  "maker:usage:opencode-go",
  "maker:claude-session-route:get",
  "maker:usage:model-pricing",
  "maker:usage:device-rows",
  "maker:api-key:present",
  "local-db:bots:list",
  "local-db:bots:get",
  "local-db:bots:dm-thread:list",
  "local-db:bots:dm-thread:ensure",
  "local-db:bots:autonomy:glance",
  "maker:bot-delegations:list",
  "maker:bot-delegation:cancel",
  "maker:bot-direct-message-thread:get",
  "maker:memory:get",
  "maker:memory:get-settings",
  "maker:list-desktop-commands",
  "maker:list-agent-commands",
  "maker:list-agent-skills",
  "maker:list-customizations",
  "maker:scan-at-resources",
  "ghosts:composer-list",
  "maker:plugins:list",
  "maker:plugins:get-state",
  "fs:resolve-path",
  "fs:resolve-path-batch",
  "fs:list-dir",
  "fs:stat-path",
  "fs:mkdir-p",
  "file-browser:remote-op",
  "git-review:remote-op",
  "text-file:read-preview",
  "learn:start",
  "learn:list-runs",
  "learn:get-proposal-diff",
  "learn:apply",
  "learn:discard",
  "learn:cancel",
  "desktop-cmd:run",
  "worktree:detect-cwd",
  "worktree:list-branches",
  "worktree:list-sparse-profiles",
  "worktree:checkout",
  "worktree:branch-sync-status",
  "worktree:sync-branch",
  "worktree:suggest-name",
  "worktree:create",
  "worktree:discard-precreated",
  "worktree:cancel-precreated",
  "worktree:removal-preview",
  "worktree:restore-status",
  "worktree:restore-for-session",
  DL_TELEGRAM_STATUS_CHANNEL,
  DL_TELEGRAM_SET_ONLINE_CHANNEL
];
var REMOTE_INVOKE_ALLOWLIST = /* @__PURE__ */ new Set([
  "maker:shared-task",
  "device-link:plugin-oauth:v3",
  "device-link:remote-desktop:v1",
  AI_VIRTUAL_DISPLAY_CHANNEL,
  ...CORE_INVOKE_CHANNELS,
  ...EXTENDED_INVOKE_CHANNELS
]);
var INVOKE_TIMEOUT_OVERRIDES_MS = {
  "maker:review:start": 9e4,
  "maker:turn-change-set:apply": 9e4,
  [FILE_PEER_CHANNEL]: 3e4,
  [COMPOSER_DRAFT_MUTATE_CHANNEL]: COMPOSER_DRAFT_MUTATE_TIMEOUT_MS,
  "device-link:remote-desktop:v1": REMOTE_DESKTOP_INVOKE_MS,
  [AI_VIRTUAL_DISPLAY_CHANNEL]: AI_VIRTUAL_DISPLAY_TIMEOUT_MS,
  "desktop-cmd:run": 4e4,
  "worktree:create": 3e5,
  "worktree:restore-for-session": 3e5,
  "maker:create-session": 12e4,
  [CREATE_SESSION_AND_ENQUEUE_CHANNEL]: 12e4,
  "maker:session:enable-orca": 12e4,
  "maker:worker:create": 12e4,
  "worktree:sync-branch": 9e4,
  "worktree:discard-precreated": 6e4,
  "worktree:cancel-precreated": 6e4,
  "maker:compact-session": 11 * 6e4,
  "maker:predict-prompt": 45e3,
  "maker:answer-plugin-call:v1": 5 * 6e4 + 3e4,
  "maker:worker:dispatch-ui-assignment": 65e3,
  [DL_SESSION_HANDOFF_CHANNEL]: 65e3,
  [ORCA_REMOTE_WORKER_WORKTREE_CHANNEL]: 18e4,
  [ORCA_REMOTE_WORKER_OPEN_CHANNEL]: ORCA_REMOTE_WORKER_OPEN_TIMEOUT_MS,
  [COMPANION_CLOUD_HAND_OVER_CHANNEL]: COMPANION_CLOUD_HAND_OVER_TIMEOUT_MS,
  [COMPANION_CLOUD_FLUSH_CHANNEL]: COMPANION_CLOUD_HAND_OVER_TIMEOUT_MS,
  [SETUP_SNAPSHOT_CHANNEL]: SETUP_SNAPSHOT_TIMEOUT_MS,
  [SETUP_TRANSFER_CHANNEL]: SETUP_TRANSFER_TIMEOUT_MS,
  [AGENT_NET_SWITCH_CHANNEL]: AGENT_NET_SWITCH_TIMEOUT_MS,
  [PEER_APP_UPDATE_CHANNEL]: PEER_APP_UPDATE_TIMEOUT_MS,
  [DEVICE_REMOTE_SETTINGS_CHANNEL]: DEVICE_REMOTE_SETTINGS_TIMEOUT_MS,
  [WOL_WAKE_CHANNEL]: WOL_WAKE_TIMEOUT_MS,
  "local-db:sessions:list": 12e3,
  "local-db:sessions:get": 12e3,
  [SESSION_DELETE_STATUS_CHANNEL]: 12e3,
  "local-db:sessions:get-many": 12e3
};

// ../../packages/device-link/src/desktopFiles.ts
var DESKTOP_FILE_CHUNK = 48 * 1024;
var DESKTOP_FILE_STREAM_CHUNK = 192 * 1024;
var DESKTOP_FILE_LIMIT = 1024 * 1024 * 1024;
var DESKTOP_FILE_PAGE_CHARS = 48 * 1024;

// ../../packages/device-link/src/remoteClipboard.ts
var CLIPBOARD_CHUNK_CHARS = 64 * 1024;
var CLIPBOARD_MAX_CHARS = 32 * 1024 * 1024;

// ../../packages/device-link/src/remoteDesktop.ts
var REMOTE_DESKTOP_CHANNEL = "device-link:remote-desktop:v1";
var DESKTOP_EXTENDED_KEY_CODES = [
  "CapsLock",
  "ShiftRight",
  "ControlRight",
  "AltRight",
  "MetaRight"
];
var DESKTOP_KEY_CODES = [
  ..."ABCDEFGHIJKLMNOPQRSTUVWXYZ".split("").map((key2) => `Key${key2}`),
  ..."0123456789".split("").map((key2) => `Digit${key2}`),
  ...Array.from({ length: 12 }, (_, i) => `F${i + 1}`),
  "Enter",
  "Escape",
  "Tab",
  "Space",
  "Backspace",
  "Delete",
  "Insert",
  "Home",
  "End",
  "PageUp",
  "PageDown",
  "ArrowUp",
  "ArrowDown",
  "ArrowLeft",
  "ArrowRight",
  "ShiftLeft",
  "ControlLeft",
  "AltLeft",
  "MetaLeft",
  "Minus",
  "Equal",
  "BracketLeft",
  "BracketRight",
  "Backslash",
  "Semicolon",
  "Quote",
  "Backquote",
  "Comma",
  "Period",
  "Slash",
  ...DESKTOP_EXTENDED_KEY_CODES
];
var codes = new Set(DESKTOP_KEY_CODES);

// ../../packages/device-link/src/providerShareCatalog.ts
var PROVIDER_SHARE_GROUP_STATUS_REQUEST = "includeSharedGroupStatus";

// ../../packages/device-link/src/invokePolicy.ts
var BACKGROUND_INVOKE_CHANNELS = /* @__PURE__ */ new Set([
  "maker:provider:list",
  "maker:provider:models-auto-refresh",
  "maker:get-capabilities",
  "maker:list-plugin-engines",
  "maker:model-catalog:read",
  "model-groups:get",
  "model-groups:get-session-binding",
  "model-groups:switch-offer",
  "maker:refresh-plugin-engines",
  "maker:get-plugin-engine-usage",
  "maker:list-available-agents",
  "maker:agent:status",
  "maker:model-context-limit:get",
  "git-context:pr-refs:list",
  "git-context:pr-refs:list-all",
  "git-context:pr-status",
  "git-context:mr-status",
  "maker:remote-resources:manifest",
  "maker:remote-resources:list",
  "maker:schedule:list",
  "maker:schedule:list-sidebar-index-runs",
  "maker:usage:device-rows",
  "maker:usage:zhipu-coding-plan",
  "provider-share:insights:v1",
  "provider-share:agent-net-link:v1",
  "maker:session-background-activity",
  "maker:session-background-tasks:list",
  "maker:predict-prompt",
  "sidebar-settings:get-project-order",
  "sidebar-settings:get-project-auto-icon",
  "sidebar-settings:get-project-icon-image",
  "maker:session:prewarm",
  "ghosts:composer-list",
  SSH_ACCESS_CHANNEL
]);
function isViewPackageBlockRequest(channel, args) {
  const operation = args?.[1];
  return channel === "maker:mcp-apps:v1" && !!operation && typeof operation === "object" && "op" in operation && operation.op === "package-read";
}
function isSubscriptionAccountsRead(args) {
  if (!args || args.length !== 1) return false;
  const request = args[0];
  if (!request || typeof request !== "object" || Array.isArray(request)) return false;
  return request.action === "read";
}
function isBackgroundInvoke(channel, args) {
  if (BACKGROUND_INVOKE_CHANNELS.has(channel) || isViewPackageBlockRequest(channel, args)) return true;
  if (channel === "maker:subscription-accounts") return isSubscriptionAccountsRead(args);
  if (channel === REMOTE_DESKTOP_CHANNEL) {
    const request2 = args?.[0];
    if (!request2 || typeof request2 !== "object" || Array.isArray(request2)) return false;
    const op = request2.op;
    return op === "screens" || op === "sessions";
  }
  if (channel === WOL_WAKE_CHANNEL) {
    const request2 = args?.[0];
    if (!request2 || typeof request2 !== "object" || Array.isArray(request2)) return false;
    const op = request2.op;
    return op === "profile" || op === "probe";
  }
  if (channel !== PROVIDER_GROUP_REMOTE_CHANNEL) return false;
  const request = args?.[0];
  if (!request || typeof request !== "object" || Array.isArray(request)) return false;
  const row = request;
  return row.action === "view" && row.display !== void 0 || row.action === "manage-share" && row.command?.action === "quota-account";
}
var INTERACTIVE_INVOKE_CHANNELS = /* @__PURE__ */ new Set([
  "device-link:subscribe",
  "device-link:unsubscribe",
  "maker:create-session",
  CREATE_SESSION_AND_ENQUEUE_CHANNEL,
  "maker:send",
  "maker:abort-session",
  "maker:input:enqueue",
  "maker:input:steer",
  "maker:input:stop",
  "maker:input:resume",
  "maker:input:retry-last-error",
  "maker:input:remove",
  "maker:resolve-interaction",
  "maker:agent-task:stop",
  "local-db:sessions:patch-meta",
  "maker:schedule:mark-run-read"
]);
function isInteractiveInvoke(channel, args) {
  if (INTERACTIVE_INVOKE_CHANNELS.has(channel)) return true;
  if (channel === DL_VOICE_CALL_CHANNEL) {
    const request2 = args?.[0];
    if (!request2 || typeof request2 !== "object" || Array.isArray(request2)) return false;
    const op2 = request2.op;
    return op2 === "start" || op2 === "play-opening-greeting" || op2 === "audio" || op2 === "finish-utterance" || op2 === "set-muted" || op2 === "interrupt" || op2 === "set-question" || op2 === "ping" || op2 === "end";
  }
  if (channel === DL_REMOTE_TERMINAL_CHANNEL) {
    const request2 = args?.[0];
    if (!request2 || typeof request2 !== "object" || Array.isArray(request2)) return false;
    const op2 = request2.op;
    return op2 === "open" || op2 === "write" || op2 === "resize" || op2 === "read" || op2 === "ping" || op2 === "restart" || op2 === "close";
  }
  if (channel !== REMOTE_AGENT_CHANNEL) return false;
  const request = args?.[0];
  if (!request || typeof request !== "object" || Array.isArray(request)) return false;
  const { op, method, payload } = request;
  if (op === "reply" && payload && typeof payload === "object" && "json" in payload) {
    const reply = payload.json;
    return !!reply && typeof reply === "object" && "type" in reply && (reply.type === "interaction" || reply.type === "callback" || reply.type === "error");
  }
  if (op === "close") return true;
  return op === "call" && (method === "send" || method === "steer" || method === "abort" || method === "requestGracefulStop" || method === "stopBackgroundTask");
}
function resolveInvokePriority(channel, backgroundHint, args) {
  if (isInteractiveInvoke(channel, args)) return "interactive";
  return backgroundHint ?? isBackgroundInvoke(channel, args) ? "background" : "foreground";
}
var DEVICE_SHARE_EXECUTE_TIMEOUT_MS = 16 * 6e4;
var PROJECT_CLONE_INVOKE_TIMEOUT_MS = 61 * 6e4;
var COALESCIBLE_LISTING_CHANNELS = /* @__PURE__ */ new Set([
  "local-db:sessions:list",
  "maker:get-capabilities",
  "maker:provider:list",
  "maker:git-safety:get",
  "maker:schedule:list-sidebar-index-runs",
  "ghosts:composer-list",
  "maker:model-catalog:read",
  "maker:list-agent-commands",
  "maker:list-agent-skills",
  "maker:list-available-agents",
  "maker:list-plugin-engines",
  "maker:remote-resources:manifest"
]);
var CONTROLLER_COALESCIBLE_LISTING_CHANNELS = /* @__PURE__ */ new Set([
  "local-db:sessions:list",
  "maker:get-capabilities",
  "maker:provider:list",
  "maker:schedule:list-sidebar-index-runs",
  "ghosts:composer-list",
  "maker:model-catalog:read",
  "maker:list-agent-commands",
  "maker:list-agent-skills",
  "maker:list-available-agents",
  "maker:list-plugin-engines",
  "maker:subscription-accounts",
  COMPOSER_DRAFT_GET_CHANNEL,
  "maker:get-pending-interactions",
  "maker:remote-resources:manifest",
  REMOTE_RESOURCE_LIST_CHANNEL
]);
function isControllerCoalescibleListingChannel(channel) {
  return channel !== void 0 && CONTROLLER_COALESCIBLE_LISTING_CHANNELS.has(channel);
}
var MAX_LISTING_KEY_CHARS = 4 * 1024;
var SESSION_LIST_DEFAULT_LIMIT = 20;
var SESSION_LIST_MAX_LIMIT = 1e3;
var MAX_COMPOSER_KNOWN_ICONS = 512;
function isPlainRecord(value) {
  if (!value || typeof value !== "object" || Array.isArray(value)) return false;
  const proto = Object.getPrototypeOf(value);
  return proto === Object.prototype || proto === null;
}
function isLiveProviderShareProbe(option) {
  return isPlainRecord(option) && (option.liveShareCatalog === true || option[PROVIDER_SHARE_GROUP_STATUS_REQUEST] === true);
}
function serializeListingKey(channel, value, fresh = false) {
  let serialized;
  try {
    serialized = JSON.stringify(value);
  } catch {
    return null;
  }
  const key2 = `${channel}\0${serialized}`;
  return key2.length <= MAX_LISTING_KEY_CHARS ? { key: key2, fresh } : null;
}
function normalizeRemoteListingArgsKey(channel, args, options) {
  const allowed = options?.allowedChannels ?? COALESCIBLE_LISTING_CHANNELS;
  if (!channel || !allowed.has(channel)) return null;
  const rawArgs = args ?? [];
  if (channel === "maker:provider:list") {
    if (isLiveProviderShareProbe(rawArgs[0])) return null;
    return serializeListingKey(channel, rawArgs);
  }
  if (channel === "maker:subscription-accounts") {
    if (rawArgs.length !== 1 || !isPlainRecord(rawArgs[0]) || rawArgs[0].action !== "read") return null;
    const entries = [];
    for (const key3 of Object.keys(rawArgs[0]).sort()) {
      const value = rawArgs[0][key3];
      if (value === void 0) continue;
      entries.push([key3, value]);
    }
    return serializeListingKey(channel, [Object.fromEntries(entries)]);
  }
  if (channel === COMPOSER_DRAFT_GET_CHANNEL || channel === "maker:get-pending-interactions") {
    if (rawArgs.length !== 1 || typeof rawArgs[0] !== "string" || rawArgs[0].length === 0) return null;
    return serializeListingKey(channel, [rawArgs[0]]);
  }
  if (channel === "maker:model-catalog:read") {
    if (rawArgs.length !== 1 || !isPlainRecord(rawArgs[0])) return null;
    const request = rawArgs[0];
    if (request.op === "locations") {
      if (Object.keys(request).some((key3) => key3 !== "op" && request[key3] !== void 0)) return null;
      return serializeListingKey(channel, [{ op: "locations" }]);
    }
    if (request.op !== "read" || typeof request.agentDeviceId !== "string" || typeof request.channel !== "string" || !Array.isArray(request.args)) {
      return null;
    }
    if (request.channel === "maker:provider:list" && isLiveProviderShareProbe(request.args[0])) {
      return null;
    }
    const entries = [];
    for (const key3 of Object.keys(request).sort()) {
      const value = request[key3];
      if (value === void 0) continue;
      entries.push([key3, value]);
    }
    return serializeListingKey(channel, [Object.fromEntries(entries)]);
  }
  if (channel === "maker:list-agent-commands") {
    if (rawArgs.length < 1 || rawArgs.length > 2 || typeof rawArgs[0] !== "string") return null;
    const rawOptions2 = rawArgs[1];
    if (rawOptions2 !== void 0 && !isPlainRecord(rawOptions2)) return null;
    const fresh2 = rawOptions2?.forceReload === true;
    const entries = [];
    if (rawOptions2) {
      for (const key3 of Object.keys(rawOptions2).sort()) {
        const value = rawOptions2[key3];
        if (value === void 0) continue;
        if (key3 === "forceReload" && typeof value === "boolean") continue;
        if (key3 === "paletteRefreshId" && typeof value === "string") continue;
        entries.push([key3, value]);
      }
    }
    return serializeListingKey(
      channel,
      entries.length > 0 ? [rawArgs[0], Object.fromEntries(entries)] : [rawArgs[0]],
      fresh2
    );
  }
  if (channel === "maker:list-agent-skills") {
    if (rawArgs.length < 1 || rawArgs.length > 2 || typeof rawArgs[0] !== "string") return null;
    const rawOptions2 = rawArgs[1];
    if (rawOptions2 !== void 0 && !isPlainRecord(rawOptions2)) return null;
    const fresh2 = rawOptions2?.forceReload === true;
    const entries = [];
    if (rawOptions2) {
      for (const key3 of Object.keys(rawOptions2).sort()) {
        const value = rawOptions2[key3];
        if (value === void 0) continue;
        if (key3 === "forceReload" && typeof value === "boolean") continue;
        if (key3 === "paletteRefreshId" && typeof value === "string") continue;
        entries.push([key3, value]);
      }
    }
    return serializeListingKey(
      channel,
      entries.length > 0 ? [rawArgs[0], Object.fromEntries(entries)] : [rawArgs[0]],
      fresh2
    );
  }
  if (channel === "ghosts:composer-list") {
    if (rawArgs.length > 2) return null;
    const rawWorkingDir = rawArgs[0];
    if (rawWorkingDir !== void 0 && typeof rawWorkingDir !== "string") return null;
    const rawOptions2 = rawArgs[1];
    const workingDir = rawWorkingDir ?? null;
    if (rawOptions2 === void 0) {
      return serializeListingKey(channel, [workingDir]);
    }
    if (!isPlainRecord(rawOptions2) || rawOptions2.iconRefs !== 1) return null;
    if (rawOptions2.omitIcons !== void 0 && typeof rawOptions2.omitIcons !== "boolean") return null;
    if (rawOptions2.knownIcons !== void 0) {
      if (!Array.isArray(rawOptions2.knownIcons) || rawOptions2.knownIcons.length > MAX_COMPOSER_KNOWN_ICONS || !rawOptions2.knownIcons.every((item) => typeof item === "string")) {
        return null;
      }
    }
    const entries = [];
    for (const key3 of Object.keys(rawOptions2).sort()) {
      const value = rawOptions2[key3];
      if (value === void 0) continue;
      if (key3 === "omitIcons" && value === false) continue;
      if (key3 === "knownIcons") {
        const sorted = [...new Set(value)].sort();
        if (sorted.length > 0) entries.push([key3, sorted]);
        continue;
      }
      entries.push([key3, value]);
    }
    return serializeListingKey(channel, [workingDir, Object.fromEntries(entries)]);
  }
  if (channel === "maker:schedule:list-sidebar-index-runs") {
    if (rawArgs.length === 0) {
      return { key: `${channel}\0[]`, fresh: false };
    }
    const rawOptions2 = rawArgs[0];
    const plainOptions2 = rawOptions2 === void 0 || rawOptions2 === null ? void 0 : isPlainRecord(rawOptions2) ? rawOptions2 : null;
    if (rawArgs.length === 1 && plainOptions2 !== null) {
      const entries = [];
      if (plainOptions2) {
        for (const key3 of Object.keys(plainOptions2).sort()) {
          const value = plainOptions2[key3];
          if (value === void 0) continue;
          if (key3 === "compact" && value === false) continue;
          entries.push([key3, value]);
        }
      }
      return serializeListingKey(channel, entries.length > 0 ? [Object.fromEntries(entries)] : []);
    }
  }
  if (channel !== "local-db:sessions:list") {
    return serializeListingKey(channel, rawArgs);
  }
  const rawLimit = rawArgs[0];
  const rawStatus = rawArgs[1];
  const rawOptions = rawArgs[2];
  const validLimit = rawLimit === void 0 || rawLimit === null || typeof rawLimit === "number";
  const validStatus = rawStatus === void 0 || rawStatus === null || typeof rawStatus === "string";
  const plainOptions = rawOptions === void 0 || rawOptions === null ? void 0 : typeof rawOptions === "object" && !Array.isArray(rawOptions) ? rawOptions : null;
  if (rawArgs.length > 3 || !validLimit || !validStatus || plainOptions === null) {
    return null;
  }
  const limit = rawLimit === void 0 || rawLimit === null ? SESSION_LIST_DEFAULT_LIMIT : Number.isFinite(rawLimit) && rawLimit > 0 ? Math.min(Math.max(Math.floor(rawLimit), 1), SESSION_LIST_MAX_LIMIT) : rawLimit;
  const status = rawStatus === "active" || rawStatus === "archived" ? rawStatus : rawStatus === void 0 || rawStatus === null || rawStatus === "all" ? "all" : rawStatus;
  const fresh = plainOptions?.fresh === true;
  const includePinned = plainOptions?.includePinned === true;
  const extraEntries = [];
  if (plainOptions) {
    for (const key3 of Object.keys(plainOptions).sort()) {
      const value = plainOptions[key3];
      if (value === void 0) continue;
      if (key3 === "fresh" && typeof value === "boolean") continue;
      if (key3 === "includePinned" && typeof value === "boolean") continue;
      if (!options?.preserveWireEncodingFlags && key3 === "tagCatalog" && value === 1) continue;
      extraEntries.push([key3, value]);
    }
  }
  let serialized;
  try {
    serialized = JSON.stringify(
      extraEntries.length > 0 ? [limit, status, includePinned, Object.fromEntries(extraEntries)] : [limit, status, includePinned]
    );
  } catch {
    return null;
  }
  const key2 = `${channel}\0${serialized}`;
  return key2.length <= MAX_LISTING_KEY_CHARS ? { key: key2, fresh } : null;
}

// ../../packages/device-link/src/invokeScheduler.ts
var MAX_ACTIVE = 12;
var MAX_BACKGROUND_ACTIVE = 4;
var MAX_BACKGROUND_BULK_ACTIVE = Math.max(1, MAX_BACKGROUND_ACTIVE - 2);
var TASK_READ_RESERVE = 2;
var MAX_FILE_ACTIVE = MAX_ACTIVE - MAX_BACKGROUND_ACTIVE - TASK_READ_RESERVE;

// ../../packages/device-link/src/metadataContinuity.ts
var PROVIDER_METADATA_TRUST_MS = 30 * 6e4;
var CATALOG_SOURCE_PUSH_CHANNELS = /* @__PURE__ */ new Set([
  "maker:provider:changed",
  "maker:agents:changed",
  "maker:model-catalog:changed",
  PROVIDER_GROUP_CHANGED_CHANNEL
]);
var SNAPSHOT_CHARACTER_BUDGET = 8 * 1024 * 1024;

// ../../packages/device-link/src/listingReadCoalescer.ts
var SUBSCRIPTION_ACCOUNTS_CHANGED_CHANNEL = "subscription-accounts:changed";
var CATALOG_INVALIDATION_PUSH_CHANNELS = /* @__PURE__ */ new Set([
  ...CATALOG_SOURCE_PUSH_CHANNELS,
  PLUGIN_ENGINES_CHANGED_CHANNEL,
  CONTROLLED_PLUGIN_ENGINES_CHANGED_CHANNEL,
  SUBSCRIPTION_ACCOUNTS_CHANGED_CHANNEL
]);

// ../../packages/device-link/src/sessionMessageReuse.ts
var MAX_BYTES = 8 * 1024 * 1024;

// ../../packages/device-link/src/historyViewDelta.ts
var MAX_CHARS = 4 * 1024 * 1024;
var MAX_PAGE_CHARS = 2 * 1024 * 1024;

// ../../packages/device-link/src/transport.ts
var TRANSPORT_DELAYED_ACK_BYTES = 32 * 1024;
var MAX_TRANSPORT_CHUNK_BYTES = 128 * 1024;
var MAX_TRANSPORT_MESSAGE_BYTES = 4 * 1024 * 1024;
var MAX_TRANSPORT_REASSEMBLY_BYTES = 16 * 1024 * 1024;
var MAX_TRANSPORT_PENDING_BYTES = 16 * 1024 * 1024;
var MAX_TRANSPORT_WEBSOCKET_BUFFERED_BYTES = 8 * 1024 * 1024;
var TRANSPORT_RETRY_INTERVAL_MS = 2e3;
var TRANSPORT_MAX_RETRY_ATTEMPTS = 5;
var TRANSPORT_RETRY_PASS_BUDGET = 8;
var TRANSPORT_PENDING_PUSH_MAX_AGE_MS = 5 * 6e4;
function byteLength(text2) {
  const buf = globalThis.Buffer;
  if (buf && typeof buf.byteLength === "function") {
    return buf.byteLength(text2, "utf8");
  }
  let bytes = 0;
  for (let index = 0; index < text2.length; index += 1) {
    const code = text2.charCodeAt(index);
    if (code <= 127) {
      bytes += 1;
    } else if (code <= 2047) {
      bytes += 2;
    } else if (code >= 55296 && code <= 56319 && index + 1 < text2.length) {
      const next = text2.charCodeAt(index + 1);
      if (next >= 56320 && next <= 57343) {
        index += 1;
        bytes += 4;
      } else {
        bytes += 3;
      }
    } else {
      bytes += 3;
    }
  }
  return bytes;
}

// ../../packages/device-link/src/invokeDelta.ts
var INVOKE_DELTA_CHANNELS = /* @__PURE__ */ new Set([
  "local-db:sessions:list",
  "maker:remote-resources:list",
  "maker:schedule:list",
  "maker:schedule:list-sidebar-index-runs",
  "ghosts:composer-list"
]);
function isInvokeDeltaChannel(channel) {
  return typeof channel === "string" && INVOKE_DELTA_CHANNELS.has(channel);
}
var MAX_DEPTH = 2;
var isPlainObject = (value) => !!value && typeof value === "object" && !Array.isArray(value);
function apply(base, patch, depth, budget) {
  if (patch === void 0) return base;
  if (!isPlainObject(patch)) throw new Error("invalid delta patch");
  if ("s" in patch) return patch.s;
  if (depth >= MAX_DEPTH) throw new Error("delta patch too deep");
  if ("a" in patch) {
    if (!Array.isArray(base) || !Array.isArray(patch.a)) throw new Error("invalid array delta");
    const lengths = /* @__PURE__ */ new Map();
    return patch.a.map((entry) => {
      if (typeof entry === "number") {
        if (!Number.isInteger(entry) || entry < 0 || entry >= base.length) throw new Error("invalid array delta index");
        let length = lengths.get(entry);
        if (length === void 0) {
          length = JSON.stringify(base[entry])?.length ?? 4;
          lengths.set(entry, length);
        }
        budget.left -= length;
        if (budget.left < 0) throw new Error("delta result too large");
        return base[entry];
      }
      if (!Array.isArray(entry) || entry.length !== 1) throw new Error("invalid array delta element");
      return entry[0];
    });
  }
  if ("o" in patch) {
    if (!isPlainObject(base) || !isPlainObject(patch.o)) throw new Error("invalid object delta");
    for (const key2 of Object.keys(patch.o)) {
      if (!Object.prototype.hasOwnProperty.call(base, key2)) throw new Error("invalid object delta key");
    }
    const result = {};
    for (const key2 of Object.keys(base)) {
      const child = Object.prototype.hasOwnProperty.call(patch.o, key2) ? patch.o[key2] : void 0;
      result[key2] = apply(base[key2], child, depth + 1, budget);
    }
    return result;
  }
  throw new Error("invalid delta patch");
}
var SAMPLE_POINTS = 8192;
function sampleInvokeResultText(text2) {
  const step = Math.max(1, Math.floor(text2.length / SAMPLE_POINTS));
  let hash = (2166136261 ^ text2.length) >>> 0;
  for (let index = 0; index < text2.length; index += step) hash = Math.imul(hash ^ text2.charCodeAt(index), 16777619);
  return Math.imul(hash ^ text2.charCodeAt(text2.length - 1), 16777619) >>> 0;
}
function applyInvokeResultPatchValue(baseText, patch, maxChars) {
  const value = apply(JSON.parse(baseText), patch, 0, { left: maxChars });
  const text2 = JSON.stringify(value);
  if (typeof text2 !== "string" || text2.length > maxChars) throw new Error("delta result too large");
  return { value, text: text2 };
}
var MAX_BASE_CHARS = 8 * 1024 * 1024;
var MAX_BASE_CHARS_PER_PEER = MAX_BASE_CHARS / 2;

// ../../packages/device-link/src/invokeTransfer.ts
var MAX_UNVERIFIED_DELTAS = 8;
var INVOKE_TRANSFER_MIN_CHARS = 4 * 1024;
var INVOKE_TRANSFER_MAX_CHARS = 4 * 1024 * 1024;
var MAX_TAG_CHARS = 128;
var MAX_CACHE_KEY_CHARS = 4 * 1024;
var MAX_CACHE_ENTRIES = 128;
var MAX_CACHE_CHARS = INVOKE_TRANSFER_MAX_CHARS;
function decodeClock() {
  return globalThis.performance?.now?.() ?? Date.now();
}
var InvokeResultCache = class {
  constructor(codec) {
    __publicField(this, "codec", codec);
    __publicField(this, "entries", /* @__PURE__ */ new Map());
    __publicField(this, "chars", 0);
    __publicField(this, "epoch", 0);
  }
  prepare(dst, payload, noResultCache = false) {
    const key2 = noResultCache ? null : cacheKey(dst, payload);
    const epoch = this.epoch;
    const cached = key2 ? this.entries.get(key2) : void 0;
    const transfer = {};
    if (this.codec?.gunzipBase64) transfer.gzip = 1;
    if (cached && (cached.unverified ?? 0) < MAX_UNVERIFIED_DELTAS) transfer.ifNoneMatch = cached.tag;
    if (key2 && transfer.gzip && isInvokeDeltaChannel(payload.channel)) transfer.delta = 1;
    const prepared = transfer.gzip || transfer.ifNoneMatch || transfer.delta ? { ...payload, transfer } : payload;
    const state = { deltaFailed: false };
    return {
      payload: prepared,
      decode: (result, observe) => this.decode(key2, epoch, cached, result, observe, state),
      retryWithoutBase: () => state.deltaFailed
    };
  }
  clear() {
    this.entries.clear();
    this.chars = 0;
    this.epoch += 1;
  }
  fence() {
    this.epoch += 1;
  }
  decode(key2, epoch, cached, result, observe, state) {
    if (!result.ok || !result.transfer) return result;
    const transfer = result.transfer;
    const failed = (err) => ({
      ok: false,
      error: {
        code: "IPC_ERROR",
        message: `[INTERNAL] invalid invoke result transfer: ${err instanceof Error ? err.message : String(err)}`
      }
    });
    const startedAt = decodeClock();
    const parsed = (text3) => {
      const inflatedAt = decodeClock();
      let value;
      try {
        value = JSON.parse(text3);
      } catch (err) {
        return failed(err);
      }
      try {
        observe?.({ inflateMs: inflatedAt - startedAt, parseMs: decodeClock() - inflatedAt });
      } catch {
      }
      return this.finishDecode(key2, epoch, transfer, text3, value);
    };
    if (transfer.notModified) {
      if (!cached || cached.tag !== transfer.tag) return failed(new Error("unexpected notModified"));
      return this.finishDecodeParsed(parsed(cached.text), key2, cached.unverified);
    }
    if (transfer.delta) {
      return this.decodeDelta(key2, cached, transfer, (text3, value, inflatedAt) => {
        try {
          observe?.({ inflateMs: inflatedAt - startedAt, parseMs: decodeClock() - inflatedAt });
        } catch {
        }
        const unverified = this.codec?.contentTag ? 0 : (cached?.unverified ?? 0) + 1;
        return this.finishDecode(key2, epoch, transfer, text3, value, unverified);
      }, state);
    }
    if (typeof transfer.gzipBase64 === "string") {
      if (this.codec?.gunzipBase64Async) {
        return this.codec.gunzipBase64Async(transfer.gzipBase64, INVOKE_TRANSFER_MAX_CHARS).then(parsed, failed);
      }
      if (!this.codec?.gunzipBase64) return failed(new Error("unexpected gzip result"));
      let text3;
      try {
        text3 = this.codec.gunzipBase64(transfer.gzipBase64, INVOKE_TRANSFER_MAX_CHARS);
      } catch (err) {
        return failed(err);
      }
      return parsed(text3);
    }
    let text2;
    try {
      text2 = JSON.stringify(result.result);
    } catch (err) {
      return failed(err);
    }
    return this.finishDecode(key2, epoch, transfer, text2, result.result, this.codec?.contentTag ? 0 : 1);
  }
  finishDecodeParsed(result, key2, unverified) {
    if (result.ok && key2 && unverified) {
      const entry = this.entries.get(key2);
      if (entry) entry.unverified = unverified;
    }
    return result;
  }
  decodeDelta(key2, cached, transfer, finish, state) {
    const delta = transfer.delta;
    const failed = (err) => {
      if (key2 && this.entries.get(key2) === cached) this.forget(key2);
      if (state) state.deltaFailed = true;
      return {
        ok: false,
        error: {
          code: "IPC_ERROR",
          message: `[INTERNAL] invalid invoke result delta: ${err instanceof Error ? err.message : String(err)}`
        }
      };
    };
    const rebuild = (patch, inflatedAt = decodeClock()) => {
      try {
        if (!cached || cached.tag !== delta.base) throw new Error("unexpected delta base");
        const { text: text2, value } = applyInvokeResultPatchValue(cached.text, patch, INVOKE_TRANSFER_MAX_CHARS);
        if (text2.length !== delta.length) throw new Error("delta length mismatch");
        if (sampleInvokeResultText(text2) !== delta.sample) throw new Error("delta sample mismatch");
        if (this.codec?.contentTag && this.codec.contentTag(text2) !== transfer.tag) throw new Error("delta tag mismatch");
        return finish(text2, value, inflatedAt);
      } catch (err) {
        return failed(err);
      }
    };
    if (typeof delta.gzipBase64 === "string") {
      const parsePatch = (text3) => {
        const inflatedAt = decodeClock();
        try {
          return rebuild(JSON.parse(text3), inflatedAt);
        } catch (err) {
          return failed(err);
        }
      };
      if (this.codec?.gunzipBase64Async) {
        return this.codec.gunzipBase64Async(delta.gzipBase64, INVOKE_TRANSFER_MAX_CHARS).then(parsePatch, failed);
      }
      if (!this.codec?.gunzipBase64) return failed(new Error("unexpected gzip delta"));
      let text2;
      try {
        text2 = this.codec.gunzipBase64(delta.gzipBase64, INVOKE_TRANSFER_MAX_CHARS);
      } catch (err) {
        return failed(err);
      }
      return parsePatch(text2);
    }
    return rebuild(delta.patch);
  }
  forget(key2) {
    const entry = this.entries.get(key2);
    if (!entry) return;
    this.chars -= entry.text.length;
    this.entries.delete(key2);
  }
  finishDecode(key2, epoch, transfer, text2, value, unverified = 0) {
    if (key2 && epoch === this.epoch) {
      if (typeof transfer.tag === "string" && transfer.tag.length <= MAX_TAG_CHARS) {
        this.remember(key2, { tag: transfer.tag, text: text2, ...unverified ? { unverified } : {} });
      } else {
        this.forget(key2);
      }
    }
    return { ok: true, result: value };
  }
  remember(key2, entry) {
    const previous = this.entries.get(key2);
    if (previous) {
      this.chars -= previous.text.length;
      this.entries.delete(key2);
    }
    if (entry.text.length > MAX_CACHE_CHARS) return;
    this.entries.set(key2, entry);
    this.chars += entry.text.length;
    while (this.entries.size > MAX_CACHE_ENTRIES || this.chars > MAX_CACHE_CHARS) {
      const [oldestKey, oldest] = this.entries.entries().next().value;
      this.chars -= oldest.text.length;
      this.entries.delete(oldestKey);
    }
  }
};
function ghostComposerTransferKey(args) {
  const options = args?.[1];
  if (options && typeof options === "object" && !Array.isArray(options) && options.iconRefs === 1) {
    return options.omitIcons === true ? "ghosts:composer-list\0iconRefs:omit" : "ghosts:composer-list\0iconRefs";
  }
  return "ghosts:composer-list\0legacy";
}
function invokeRequestKey(payload) {
  if (payload.channel === "ghosts:composer-list") {
    return ghostComposerTransferKey(payload.args);
  }
  if (payload.channel === "local-db:sessions:list" || payload.channel === "maker:schedule:list-sidebar-index-runs") {
    const normalized = normalizeRemoteListingArgsKey(payload.channel, payload.args, {
      preserveWireEncodingFlags: true
    });
    if (normalized) return normalized.key.length <= MAX_CACHE_KEY_CHARS ? normalized.key : null;
  }
  let args;
  try {
    args = JSON.stringify(payload.args ?? []);
  } catch {
    return null;
  }
  const key2 = `${payload.channel}\0${args}`;
  return key2.length <= MAX_CACHE_KEY_CHARS ? key2 : null;
}
function cacheKey(dst, payload) {
  const request = invokeRequestKey(payload);
  const key2 = request ? `${dst}\0${request}` : null;
  return key2 && key2.length <= MAX_CACHE_KEY_CHARS ? key2 : null;
}

// ../../packages/device-link/src/pushTransferDictionary.ts
var FRAGMENTS = [
  '"source":"pi"',
  '"source":"codex"',
  '"agentKind":"codex"',
  '"agentKind":"pi"',
  '"remoteContentTruncated":true',
  '"mobileToolResultProjected":true',
  "\\n[remote content truncated]",
  '"outputOmitted":true',
  '"inputSummary":"',
  '"processMedia":[',
  '{"sessionId":"","patch":{"title":"","status":"archived"}}',
  '{"sessionId":"","activity":{"status":"idle","isRunning":false,"updatedAt":,"unread":false,"title":"","lastMessagePreview":""}}',
  '{"sessionId":"","status":"idle"}',
  '{"sessionId":"","status":"running"}',
  '{"sessionId":""}',
  '{"type":"done","data":{"type":"result","subtype":"success","is_error":false,"duration_ms":,"num_turns":,"result":"","stop_reason":"end_turn","total_cost_usd":,"usage":{"input_tokens":,"output_tokens":,"cache_read_input_tokens":,"cache_creation_input_tokens":},"modelUsage":{},"requestUsage":{},"usageSegments":[],"usageSegmentsComplete":true},"source":"claude-code"}',
  '{"type":"status","data":{"status":"Done","tokenUsage":,"contextTokens":,"contextWindow":,"outputTokens":,"durationMs":,"tokenSpeed":,"generationReliable":false,"generationActive":false,"requestUsage":{"epoch":,"models":[{"model":"claude-","inputTokens":,"outputTokens":,"cacheReadTokens":,"cacheCreateTokens":}]},"isRunning":false},"source":"claude-code"}',
  '{"type":"usage","data":{"inputTokens":,"outputTokens":,"cacheReadTokens":,"cacheCreationTokens":,"contextTokens":,"contextWindow":}}',
  '{"sessionId":"","message":{"id":"","rowid":,"clientId":"","sessionId":"","role":"tool_result","content":"","toolUseId":"toolu_","agentMeta":{"uuid":"","sdkSessionId":"","model":"claude-","requestId":"req_"},"agentKind":"cc","createdAt":"2026-"}}',
  '"role":"user"',
  '"role":"thinking"',
  '"role":"tool_use","content":{"toolName":"","input":{}}',
  '"role":"assistant"',
  '{"type":"tool_result_full","data":{"toolUseId":"toolu_","fullText":""}}',
  '{"type":"tool_result","data":{"summary":"","toolUseIds":["toolu_"]}}',
  '{"type":"tool_result","data":{"toolUseId":"toolu_","content":"","isError":false},"source":"claude-code"}',
  '"toolName":"TodoWrite","input":{"todos":[{"content":"","status":"pending","activeForm":""}]}',
  '"toolName":"Write","input":{"file_path":"","content":""}',
  '"toolName":"Edit","input":{"file_path":"","old_string":"","new_string":"","replace_all":false}',
  '"toolName":"Grep","input":{"pattern":"","path":"","output_mode":"content","-n":true}',
  '"toolName":"Read","input":{"file_path":""}',
  '{"type":"tool_use","data":{"toolUseId":"toolu_","toolName":"Bash","input":{"command":"","description":""}},"source":"claude-code"}',
  '{"type":"status","data":{"status":"Generating...","isRunning":true},"source":"claude-code"}',
  '{"type":"thinking","data":{"stage":"start","blockId":"thinking-","startedAt":}',
  '{"type":"thinking","data":{"stage":"final","blockId":"thinking-","text":"","durationMs":}',
  '{"type":"thinking","data":{"stage":"delta","blockId":"thinking-","text":""},"source":"claude-code"',
  '{"type":"text","data":{"text":"","isFinal":true},"source":"claude-code"',
  '{"sessionId":"","events":[{"sessionId":"","event":{"type":"text","data":{"text":"","isFinal":false},"source":"claude-code","agentMeta":{"uuid":"","sdkSessionId":"","model":"claude-","requestId":"req_"},"turnOrigin":{"kind":"user"},"turnAttemptToken":},"persistId":""}]}'
];
var PUSH_TRANSFER_DICTIONARY_V1 = FRAGMENTS.join("");
if (!/^[\x20-\x7e]*$/.test(PUSH_TRANSFER_DICTIONARY_V1)) {
  throw new Error("PUSH_TRANSFER_DICTIONARY_V1 must be printable ASCII");
}

// ../../packages/device-link/src/pushTransfer.ts
var PUSH_TRANSFER_MAX_BYTES = 512 * 1024;

// ../../packages/device-link/src/directCapacity.ts
var DIRECT_LINK_IDLE_MS = 5 * 6e4;

// ../../packages/device-link/src/directNegotiation.ts
var DIRECT_LINK_MAX_SDP = 128 * 1024;

// ../../packages/device-link/src/pluginSyncProtocol.ts
var PLUGIN_SYNC_MAX_BYTES = 64 * 1024;

// ../../packages/device-link/src/transportBacklog.ts
var BACKLOG_WARN_BYTES = 4 * 1024 * 1024;

// ../../packages/device-link/src/selfHostedRelayAuth.ts
var RELAY_FRAME_MAX_SKEW_MS = 10 * 60 * 1e3;
var KEY_32_PATTERN = /^[A-Za-z0-9_-]{43}$/;
var ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
var ALPHABET_CODES = Uint8Array.from(ALPHABET, (ch) => ch.charCodeAt(0));
var ALPHABET_INDEX = new Int16Array(128).fill(-1);
for (let i = 0; i < ALPHABET.length; i++) ALPHABET_INDEX[ALPHABET.charCodeAt(i)] = i;
var SHARED_TEXT_ENCODER = typeof TextEncoder !== "undefined" ? new TextEncoder() : null;
var BASE64_CHUNK_BYTES = 12288;
function encodeBase64Url(bytes) {
  const len = bytes.length;
  if (len === 0) return "";
  const parts = [];
  const codes2 = [];
  for (let start = 0; start < len; start += BASE64_CHUNK_BYTES) {
    const end = Math.min(len, start + BASE64_CHUNK_BYTES);
    codes2.length = 0;
    for (let i = start; i < end; i += 3) {
      const a2 = bytes[i];
      const hasB = i + 1 < end;
      const hasC = i + 2 < end;
      const b = hasB ? bytes[i + 1] : 0;
      const c = hasC ? bytes[i + 2] : 0;
      codes2.push(
        ALPHABET_CODES[a2 >> 2],
        ALPHABET_CODES[(a2 & 3) << 4 | b >> 4]
      );
      if (hasB) codes2.push(ALPHABET_CODES[(b & 15) << 2 | c >> 6]);
      if (hasC) codes2.push(ALPHABET_CODES[c & 63]);
    }
    parts.push(String.fromCharCode(...codes2));
  }
  return parts.length === 1 ? parts[0] : parts.join("");
}
function decodeBase64Url(value) {
  if (value.length % 4 === 1) return null;
  const out = new Uint8Array(Math.floor(value.length * 3 / 4));
  let bits = 0;
  let acc = 0;
  let index = 0;
  for (let i = 0; i < value.length; i++) {
    const code = value.charCodeAt(i);
    const digit = code < 128 ? ALPHABET_INDEX[code] : -1;
    if (digit < 0) return null;
    acc = acc << 6 | digit;
    bits += 6;
    if (bits >= 8) {
      bits -= 8;
      out[index++] = acc >> bits & 255;
    }
  }
  if ((acc & (1 << bits) - 1) !== 0) return null;
  return out;
}
function utf8Bytes(text2) {
  if (SHARED_TEXT_ENCODER) return SHARED_TEXT_ENCODER.encode(text2);
  const out = [];
  for (let i = 0; i < text2.length; i++) {
    let code = text2.charCodeAt(i);
    if (code >= 55296 && code <= 56319 && i + 1 < text2.length) {
      const next = text2.charCodeAt(i + 1);
      if (next >= 56320 && next <= 57343) {
        code = 65536 + (code - 55296 << 10) + (next - 56320);
        i++;
      }
    }
    if (code >= 55296 && code <= 57343) code = 65533;
    if (code < 128) out.push(code);
    else if (code < 2048) out.push(192 | code >> 6, 128 | code & 63);
    else if (code < 65536) out.push(224 | code >> 12, 128 | code >> 6 & 63, 128 | code & 63);
    else out.push(240 | code >> 18, 128 | code >> 12 & 63, 128 | code >> 6 & 63, 128 | code & 63);
  }
  return Uint8Array.from(out);
}
function isRelayPublicKey(value) {
  return typeof value === "string" && KEY_32_PATTERN.test(value) && decodeBase64Url(value) !== null;
}

// ../../packages/device-link/src/directPath.ts
var DIRECT_PATH_HIGH_WATER_BYTES = 1024 * 1024;
var PROVIDER_SHARE_DIRECT_LEASE_MS = 30 * 6e4;
var DIRECT_PATH_SIGNALING_GRACE_MS = 30 * 6e4;

// ../../packages/device-link/src/client.ts
var PROVIDER_SHARE_SIGNAL_ROUTE_TTL_MS = 2 * 6e4;
var SLOW_PONG_STABLE_MS = 10 * 6e4;
var SERVER_RETRY_MAX_WAIT_MS = 10 * 6e4;
var SOCKET_DATA_HIGH_WATER_BYTES = 512 * 1024;
var SOCKET_DATA_LOW_WATER_BYTES = 128 * 1024;
var SOCKET_CONTROL_RESERVE_BYTES = 64 * 1024;
var SOCKET_SEND_CREDIT_BYTES = 64 * 1024;
var RELIABLE_ACK_BATCH_BYTES = 256 * 1024;
var RELIABLE_RETRY_BYTES_PER_INTERVAL = 16 * 1024;
var MAX_LEGACY_INBOUND_BYTES = 16 * 1024 * 1024;
var LINK_OPEN_LOST = "LINK_OPEN_LOST";
var PEER_UNREACHABLE = "PEER_UNREACHABLE";
var PEER_NOT_REACHED_MESSAGE = "peer is listed online but could not be reached yet";
var PEER_NOT_REACHED_UNSENT_MESSAGE = `${PEER_NOT_REACHED_MESSAGE} (request not sent)`;
var DEFAULT_TIMING = {
  reconnectBaseMs: 1e3,
  reconnectMaxMs: 3e4,
  reconnectStableResetMs: 1e4,
  pingIntervalMs: 2e4,
  pongMissLimit: 3,
  requestTimeoutMs: 3e4,
  getTokenTimeoutMs: 15e3,
  handshakeTimeoutMs: 15e3,
  transportRetryIntervalMs: TRANSPORT_RETRY_INTERVAL_MS,
  transportMaxRetryAttempts: TRANSPORT_MAX_RETRY_ATTEMPTS,
  transportRetryPassBudget: TRANSPORT_RETRY_PASS_BUDGET,
  presenceRetryIntervalMs: 500,
  stalledLinkPendingMaxAgeMs: 6e4,
  congestionBackoffBaseMs: 5e3,
  congestionBackoffMaxMs: 3e4,
  congestionStableResetMs: 15 * 6e4,
  duplicateIdentityCooldownBaseMs: 5e3,
  duplicateIdentityCooldownMaxMs: 6e4,
  duplicateIdentityStreakResetMs: 5 * 6e4
};
function computeDuplicateIdentityCooldownMs(input) {
  const streak = Number.isFinite(input.streak) ? Math.max(0, Math.floor(input.streak)) : 0;
  if (streak === 0) return 0;
  return Math.min(input.baseMs * 2 ** (streak - 1), input.maxMs);
}

// ../../packages/device-link/src/remoteDesktopVideoRoute.ts
var PASSING_OFFER_REFUSALS = /* @__PURE__ */ new Set([
  "DESKTOP_VIDEO_BUSY",
  "DESKTOP_VIDEO_STOPPED",
  "DESKTOP_VIDEO_UNAVAILABLE"
]);
var DIAGNOSTIC_OFFER_CODES = /* @__PURE__ */ new Set([
  ...PASSING_OFFER_REFUSALS,
  "DESKTOP_VIDEO_TIMEOUT",
  "DESKTOP_CAPTURE_PENDING",
  "DESKTOP_AUDIO_UNAVAILABLE",
  "DESKTOP_SCREEN_PERMISSION_REQUIRED",
  "DESKTOP_LOCK_SCREEN_SERVICE_REQUIRED",
  "DESKTOP_DISPLAY_MISSING",
  "DESKTOP_LEASE_EXPIRED",
  "DESKTOP_DISABLED",
  "DESKTOP_STOPPED",
  "DESKTOP_BUSY",
  "DESKTOP_UNAVAILABLE",
  "INVOKE_TIMEOUT",
  "NOT_CONNECTED",
  "DEVICE_OFFLINE"
]);

// ../../packages/device-link/src/fileTransferPolicy.ts
var FILE_PEER_STREAM_READS_RELAY = 2;
var FILE_PEER_STREAM_READS_MAX = 6;
var FILE_PEER_MIN_BYTES_PER_SECOND = 32 * 1024;
var NARROW_LINE_BLOCK_BYTES = 64 * 1024;
var STREAM_MIN_WINDOW_BYTES = FILE_PEER_STREAM_READS_RELAY * FILE_PEER_WRITE_BATCH_BYTES;
var STREAM_MAX_WINDOW_BYTES = FILE_PEER_STREAM_READS_MAX * FILE_PEER_WRITE_BATCH_BYTES;

// ../../packages/device-link/src/fileAccess.ts
var FILE_INLINE_MAX_BYTES = 64 * 1024;

// ../../packages/device-link/src/remoteDisabledCooldown.ts
var REMOTE_DISABLED_COOLDOWN_BASE_MS = 5 * 6e4;
var REMOTE_DISABLED_COOLDOWN_MAX_MS = 30 * 6e4;
var PEER_UNREACHABLE_BACKOFF_MAX_MS = 5 * 6e4;

// ../../packages/device-link/src/sharedTaskInvitation.ts
function sharedTaskInvitationServer(value) {
  try {
    const url = new URL(value);
    if (url.username || url.password || url.search || url.hash) return null;
    if (url.protocol !== "https:" && !(url.protocol === "http:" && ["localhost", "127.0.0.1", "[::1]"].includes(url.hostname))) return null;
    return url.origin + url.pathname.replace(/\/+$/, "");
  } catch {
    return null;
  }
}

// ../../packages/device-link/src/providerShareApi.ts
var INVITATION = /^[A-Za-z0-9_-]{43}$/;
function isProviderShareInvitation(value) {
  return typeof value === "string" && INVITATION.test(value);
}

// ../../packages/device-link/src/providerShareInvitation.ts
var PROVIDER_SHARE_INVITATION_PATH = "/provider-share/join";
var PROVIDER_SHARE_LINK_TTL_MS = 24 * 60 * 6e4;
var APPS = /* @__PURE__ */ new Set(["cindy", "cindycn", "cindydev"]);
function buildProviderShareLink(invitation, server2, app = "cindy") {
  const base = sharedTaskInvitationServer(server2);
  if (!isProviderShareInvitation(invitation) || !base || !APPS.has(app)) throw new Error("Invalid provider share invitation");
  return `${base}${PROVIDER_SHARE_INVITATION_PATH}#${invitation}${app === "cindy" ? "" : "?app=" + app}`;
}
function parseProviderShareInvitationIntent(value) {
  if (value.length > 4096) return null;
  try {
    const url = new URL(value);
    if (!["cindy:", "cindycn:", "cindydev:"].includes(url.protocol) || url.username || url.password || url.port || url.hash) return null;
    if (url.host !== "provider-share" || url.pathname !== "/join") return null;
    if ([...url.searchParams.keys()].some((key2) => key2 !== "invitation" && key2 !== "server")) return null;
    if (url.searchParams.getAll("invitation").length !== 1 || url.searchParams.getAll("server").length !== 1) return null;
    const invitation = url.searchParams.get("invitation");
    const server2 = sharedTaskInvitationServer(url.searchParams.get("server") ?? "");
    return isProviderShareInvitation(invitation) && server2 ? { invitation, server: server2 } : null;
  } catch {
    return null;
  }
}
function parseProviderShareLink(input) {
  if (input.length > 8192) return null;
  const links = input.trim().match(/https?:\/\/[^\s<>"'，。！？、（）「」“”‘’[\])]+/g)?.filter((link) => {
    try {
      return new URL(link.replace(/[.,;!?]+$/, "")).pathname.endsWith(PROVIDER_SHARE_INVITATION_PATH);
    } catch {
      return false;
    }
  });
  if (links?.length !== 1) return null;
  try {
    const url = new URL(links[0].replace(/[.,;!?]+$/, ""));
    if (url.search || url.username || url.password) return null;
    const [invitation, hint, extra] = url.hash.slice(1).split("?");
    if (extra !== void 0 || hint !== void 0 && !/^app=(cindy|cindycn|cindydev)$/.test(hint)) return null;
    if (!isProviderShareInvitation(invitation)) return null;
    const server2 = sharedTaskInvitationServer(url.origin + url.pathname.slice(0, -PROVIDER_SHARE_INVITATION_PATH.length));
    return server2 ? { invitation, server: server2 } : null;
  } catch {
    return null;
  }
}

// ../../packages/device-link/src/selfHostedRelay.ts
var RELAY_APPS = /* @__PURE__ */ new Set(["cindy", "cindycn", "cindydev"]);
var MAX_LINK_LENGTH = 2048;
var JOIN_CODE_PATTERN = /^[A-Za-z0-9_-]{16,256}$/;
var PAIR_SECRET_PATTERN = /^[A-Za-z0-9_-]{43}$/;
var API_PREFIX = "/api/device-link";
var V2_CODE_PATTERN = /^[A-Za-z0-9_-]{32}$/;
var ACCOUNT_TAG_PATTERN = /^[A-Za-z0-9_-]{22}$/;
var UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
var OWNER_NAME_MAX = 64;
function ownerNameOf(value) {
  const name = value?.trim();
  return name && name.length <= OWNER_NAME_MAX ? name : null;
}
function normalizeRelayBaseUrl(value) {
  let url;
  try {
    url = new URL(value.trim());
  } catch {
    return null;
  }
  if (url.protocol !== "http:" && url.protocol !== "https:") return null;
  if (url.username || url.password || url.search || url.hash || !url.hostname) return null;
  const pathname = url.pathname.replace(/\/+$/, "");
  if (pathname.startsWith(API_PREFIX)) return null;
  return `${url.protocol}//${url.host}${pathname}`;
}
function parseRelayJoinLink(value) {
  const trimmed = value.trim();
  if (!trimmed || trimmed.length > MAX_LINK_LENGTH) return null;
  const match = /^(?:([a-z]+):\/\/relay|\/relay)\/join\/?\?(.*)$/i.exec(trimmed);
  if (!match) return null;
  if (match[1] && !RELAY_APPS.has(match[1].toLowerCase())) return null;
  const params = new URLSearchParams(match[2]);
  const rawBase = params.get("u");
  const code = params.get("c");
  const ownerPublicKey = params.get("o");
  const pairSecret = params.get("s");
  const agentNetCode = params.get("a");
  if (!rawBase || code !== null && !JOIN_CODE_PATTERN.test(code)) return null;
  if (!isRelayPublicKey(ownerPublicKey) || !pairSecret || !PAIR_SECRET_PATTERN.test(pairSecret)) return null;
  if (agentNetCode !== null && !V2_CODE_PATTERN.test(agentNetCode)) return null;
  const relayId = params.get("r");
  if (code === null && (agentNetCode === null || !relayId || !UUID_PATTERN.test(relayId))) return null;
  const ownerName = ownerNameOf(params.get("n"));
  const tenantCode = params.get("g");
  const ownerAccountTag = params.get("h");
  if (tenantCode === null !== (ownerAccountTag === null)) return null;
  if (tenantCode !== null && (!V2_CODE_PATTERN.test(tenantCode) || !ACCOUNT_TAG_PATTERN.test(ownerAccountTag))) return null;
  const baseUrl = normalizeRelayBaseUrl(rawBase);
  return baseUrl ? {
    baseUrl,
    ...code ? { code } : {},
    ownerPublicKey,
    pairSecret,
    ...agentNetCode ? { agentNetCode } : {},
    ...tenantCode && ownerAccountTag ? { tenantCode, ownerAccountTag } : {},
    ...ownerName ? { ownerName } : {},
    ...code === null && relayId ? { relayId } : {}
  } : null;
}

// ../../packages/device-link/src/relayAccountDirectory.ts
var RELAY_ACCOUNT_JOIN_TTL_MS = 10 * 60 * 1e3;
var RELAY_ACCOUNT_INVITE_WAIT_MS = 45 * 1e3;
var RELAY_ACCOUNT_ACK_WAIT_MS = 12 * 1e3;
var ID_PATTERN = /^[A-Za-z0-9._:-]{1,128}$/;
var RELAY_ID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
var MAX_ENTRIES = 32;
function isRecord(value) {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}
function text(value, max) {
  return typeof value === "string" && value.trim() && value.length <= max ? value : null;
}
function time(value) {
  return typeof value === "number" && Number.isFinite(value) && value > 0 ? value : null;
}
function parseOffer(ownerDeviceId, raw) {
  if (!ID_PATTERN.test(ownerDeviceId) || !isRecord(raw)) return null;
  const ownerDeviceName = text(raw.ownerDeviceName, 128);
  const relayId = typeof raw.relayId === "string" && RELAY_ID_PATTERN.test(raw.relayId) ? raw.relayId : null;
  const name = text(raw.name, 64);
  const baseUrl = typeof raw.baseUrl === "string" ? normalizeRelayBaseUrl(raw.baseUrl) : null;
  const kind = raw.kind === "server" || raw.kind === "host" || raw.kind === "shared" ? raw.kind : null;
  const updatedAt = time(raw.updatedAt);
  if (!ownerDeviceName || !relayId || !name || !baseUrl || !kind || !updatedAt || !isRelayPublicKey(raw.ownerPublicKey)) return null;
  return {
    ownerDeviceId,
    ownerDeviceName,
    relayId,
    name,
    baseUrl,
    ownerPublicKey: raw.ownerPublicKey,
    kind,
    ...kind === "shared" ? { sharedBy: text(raw.sharedBy, 64) } : {},
    updatedAt
  };
}
function parseRelayAccountOffers(value) {
  const offers = isRecord(value) && value.v === 1 && isRecord(value.offers) ? value.offers : {};
  return Object.entries(offers).slice(0, MAX_ENTRIES).flatMap(([deviceId, raw]) => {
    const offer = parseOffer(deviceId, raw);
    return offer ? [offer] : [];
  });
}
function parseRequest(deviceId, raw) {
  if (!ID_PATTERN.test(deviceId) || !isRecord(raw)) return null;
  const requestId = typeof raw.requestId === "string" && RELAY_ID_PATTERN.test(raw.requestId) ? raw.requestId : null;
  const deviceName = text(raw.deviceName, 128);
  const platform = text(raw.platform, 32);
  const relayId = typeof raw.relayId === "string" && RELAY_ID_PATTERN.test(raw.relayId) ? raw.relayId : null;
  const ownerDeviceId = typeof raw.ownerDeviceId === "string" && ID_PATTERN.test(raw.ownerDeviceId) ? raw.ownerDeviceId : null;
  const createdAt = time(raw.createdAt);
  if (!requestId || !deviceName || !platform || !relayId || !ownerDeviceId || !createdAt || !isRelayPublicKey(raw.publicKey)) return null;
  return { requestId, deviceId, deviceName, platform, relayId, ownerDeviceId, publicKey: raw.publicKey, createdAt };
}
function parseInvite(raw) {
  if (!isRecord(raw)) return null;
  const requestId = typeof raw.requestId === "string" && RELAY_ID_PATTERN.test(raw.requestId) ? raw.requestId : null;
  const relayId = typeof raw.relayId === "string" && RELAY_ID_PATTERN.test(raw.relayId) ? raw.relayId : null;
  const expiresAt = time(raw.expiresAt);
  if (!requestId || !relayId || !expiresAt) return null;
  if (raw.error === "RELAY_UNAVAILABLE") return { requestId, relayId, error: raw.error, expiresAt };
  if (raw.pending === true && raw.link === void 0) return { requestId, relayId, pending: true, expiresAt };
  const link = typeof raw.link === "string" ? parseRelayJoinLink(raw.link) : null;
  return link ? { requestId, relayId, link: raw.link, expiresAt } : null;
}
function parseRelayAccountJoinBoard(value, now2) {
  const board = { requests: {}, invites: {} };
  if (!isRecord(value) || value.v !== 1) return board;
  const requests = isRecord(value.requests) ? Object.entries(value.requests).slice(0, MAX_ENTRIES) : [];
  for (const [deviceId, raw] of requests) {
    const request = parseRequest(deviceId, raw);
    if (request && request.createdAt + RELAY_ACCOUNT_JOIN_TTL_MS > now2) board.requests[deviceId] = request;
  }
  const invites = isRecord(value.invites) ? Object.entries(value.invites).slice(0, MAX_ENTRIES) : [];
  for (const [deviceId, raw] of invites) {
    const invite = ID_PATTERN.test(deviceId) ? parseInvite(raw) : null;
    if (invite && invite.expiresAt > now2) board.invites[deviceId] = invite;
  }
  return board;
}
function serializeRelayAccountJoinBoard(board) {
  return { v: 1, requests: board.requests, invites: board.invites };
}

// ../../packages/device-link/src/pluginPages.ts
var PLUGIN_PAGE_MAX_BUNDLE_BYTES = 64 * 1024 * 1024;
var PLUGIN_PAGE_MAX_MESSAGE_BYTES = 48 * 1024;

// ../../packages/device-link/src/pluginOauth.ts
var PLUGIN_OAUTH_TTL_MS = 5 * 6e4;

// ../../packages/device-link/src/viewPackageCache.ts
var maxCacheBytes = 32 * 1024 * 1024;

// ../../packages/agent-net/src/portableBytes.ts
function fromBase64Url(text2) {
  const result = decodeBase64Url(text2);
  if (result === null) throw new Error("INVALID_BASE64URL");
  return result;
}
var toBase64Url = encodeBase64Url;
var cachedEncoderCtor;
var cachedEncoder = null;
var cachedDecoderCtor;
var cachedDecoder = null;
var utf8 = (text2) => {
  const Ctor = globalThis.TextEncoder;
  if (typeof Ctor === "function") {
    if (Ctor !== cachedEncoderCtor) {
      cachedEncoderCtor = Ctor;
      cachedEncoder = new Ctor();
    }
    return cachedEncoder.encode(text2);
  }
  return utf8Bytes(text2);
};
function decodeUtf8(bytes) {
  const Ctor = globalThis.TextDecoder;
  if (typeof Ctor === "function") {
    if (Ctor !== cachedDecoderCtor) {
      cachedDecoderCtor = Ctor;
      cachedDecoder = new Ctor("utf-8", { fatal: true });
    }
    return cachedDecoder.decode(bytes);
  }
  const chunks = [], units = [];
  const continuation = (offset) => {
    const value = bytes[offset];
    if (value === void 0 || (value & 192) !== 128) throw new Error("INVALID_UTF8");
    return value & 63;
  };
  for (let at2 = 0; at2 < bytes.length; ) {
    const first = bytes[at2++];
    let code;
    if (first < 128) code = first;
    else if (first >= 194 && first <= 223) {
      code = (first & 31) << 6 | continuation(at2++);
    } else if (first >= 224 && first <= 239) {
      const second = continuation(at2++), third = continuation(at2++);
      code = (first & 15) << 12 | second << 6 | third;
      if (code < 2048 || code >= 55296 && code <= 57343) throw new Error("INVALID_UTF8");
    } else if (first >= 240 && first <= 244) {
      code = (first & 7) << 18 | continuation(at2++) << 12 | continuation(at2++) << 6 | continuation(at2++);
      if (code < 65536 || code > 1114111) throw new Error("INVALID_UTF8");
    } else throw new Error("INVALID_UTF8");
    if (code <= 65535) units.push(code);
    else {
      code -= 65536;
      units.push(55296 | code >>> 10, 56320 | code & 1023);
    }
    if (units.length >= 4096) {
      chunks.push(String.fromCharCode(...units));
      units.length = 0;
    }
  }
  if (units.length) chunks.push(String.fromCharCode(...units));
  return chunks.join("");
}
var keyHex = (text2) => Array.from(fromBase64Url(text2), (byte) => byte.toString(16).padStart(2, "0")).join("");
function concatBytes(parts) {
  const result = new Uint8Array(parts.reduce((sum, part) => sum + part.length, 0));
  let offset = 0;
  for (const part of parts) {
    result.set(part, offset);
    offset += part.length;
  }
  return result;
}

// native/portable/directAttachment.ts
async function directAttachment(socket, device, bytes, metadata, invoke, current, progress, diagnose = () => {
}) {
  if (!device || isScopedPeer(device) || device.startsWith("guest:") || bytes.length !== metadata.size || !bytes.length || bytes.length > 30 * 1024 * 1024 || !/^[a-f0-9]{64}$/.test(metadata.sha256)) {
    throw new Error("INVALID_PEER_ATTACHMENT");
  }
  let active = true;
  const encrypted = () => socket.supports(device) && socket.pathTo(device) !== null;
  const check2 = () => {
    current();
    if (!active || !encrypted() || socket.pathTo(device) !== "direct") throw new Error("FILE_PEER_UNAVAILABLE");
  };
  const cleanup = () => {
    if (!encrypted()) throw new Error("FILE_PEER_UNAVAILABLE");
  };
  const call = async (request, guard = check2) => {
    guard();
    return invoke(request, guard);
  };
  const fallback = (code) => {
    current();
    diagnose("fallback", code);
    return "";
  };
  let connection;
  try {
    check2();
    const caps = await call({ action: "caps" });
    if (caps?.version !== 1 || caps.streamTransport !== true || caps.attachments !== true || !canSendPeerAttachment(caps, bytes.length) || caps.maxBytes !== void 0 && (!Number.isSafeInteger(caps.maxBytes) || caps.maxBytes < bytes.length)) return fallback("FILE_PEER_UNSUPPORTED");
    const opened = await call({ action: "stream-open" });
    if (typeof opened?.connection !== "string" || !/^[a-f0-9-]{36}$/.test(opened.connection)) return fallback("FILE_PEER_ANSWER");
    connection = opened.connection;
    const result = await uploadPeerAttachment(metadata, async (offset, length) => {
      check2();
      const data = toBase64Url(bytes.subarray(offset, offset + length)).replace(/-/g, "+").replace(/_/g, "/");
      return data + "=".repeat((4 - data.length % 4) % 4);
    }, async (request, timeoutMs, body) => {
      const payload = JSON.stringify({ channel: FILE_PEER_CHANNEL, args: [{ action: "attachment", connection, request }] });
      const raw = await call({ action: "stream-rpc", connection, payload, timeoutMs, body }, request.op === "cancel" ? cleanup : check2);
      const reply = JSON.parse(raw);
      if (reply?.ok !== true) throw new Error("FILE_PEER_UPLOAD");
      return reply.result;
    }, check2, (loaded) => {
      check2();
      progress(loaded, bytes.length);
    }, caps.streamAttachments === true);
    diagnose("direct", "OK");
    return result;
  } catch (error) {
    const code = error?.code ?? (error instanceof Error ? error.message : "");
    return fallback([
      "FILE_PEER_UNAVAILABLE",
      "FILE_PEER_UPLOAD",
      "INVALID_PEER_ATTACHMENT",
      "FILE_PEER_EXPIRED",
      "ACCESS_REVOKED",
      "INVOKE_TIMEOUT"
    ].includes(code) ? code : "FILE_PEER_RPC_FAILED");
  } finally {
    active = false;
    if (connection) void call({ action: "close", connection }, cleanup).catch(() => {
    });
  }
}

// native/portable/directReadWatch.ts
var READ_STALL_WINDOW_MS = 4e3;
var WATCHED_READ_CHANNELS = /* @__PURE__ */ new Set([
  "local-db:sessions:list",
  "local-db:sessions:get",
  "local-db:messages:view",
  "maker:model-catalog:read",
  "maker:remote-resources:list",
  "maker:session-background-activity",
  "git-context:pr-status",
  "git-context:mr-status"
]);
function createDirectReadWatch(pathTo, directStalled) {
  const peers = /* @__PURE__ */ new Map();
  const watchRead = (deviceId, channel) => {
    if (!WATCHED_READ_CHANNELS.has(channel)) return;
    let watch = peers.get(deviceId);
    if (!watch) {
      watch = { pending: /* @__PURE__ */ new Map() };
      peers.set(deviceId, watch);
    }
    const state = watch;
    const pending = state.pending;
    const requests = pending.get(channel) ?? /* @__PURE__ */ new Set();
    const request = { startedAt: performance.now() };
    requests.add(request);
    pending.set(channel, requests);
    const arm = (reported = false, delayMs = READ_STALL_WINDOW_MS) => {
      if (pending.size < 2 || state.timer !== void 0) return;
      const path = pathTo(deviceId);
      const armedAt = performance.now();
      state.timer = setTimeout(() => {
        state.timer = void 0;
        const now2 = performance.now();
        if (path !== pathTo(deviceId) || now2 - armedAt >= READ_STALL_WINDOW_MS * 2) {
          arm();
          return;
        }
        if (path === "direct" && !reported) {
          const oldest = Array.from(pending.values(), (reads) => reads.values().next().value.startedAt).sort((a2, b) => a2 - b);
          const overlapMs = now2 - oldest[1];
          if (overlapMs < READ_STALL_WINDOW_MS) {
            arm(false, Math.ceil(READ_STALL_WINDOW_MS - overlapMs));
            return;
          }
          directStalled(deviceId);
          reported = true;
        }
        if (peers.get(deviceId) === state) arm(pathTo(deviceId) === path && reported);
      }, delayMs);
    };
    arm();
    return () => {
      if (peers.get(deviceId) !== state || !requests.delete(request)) return;
      if (!requests.size) pending.delete(channel);
      if (pending.size >= 2) return;
      clearTimeout(state.timer);
      state.timer = void 0;
      if (!pending.size) peers.delete(deviceId);
    };
  };
  const clear = () => {
    for (const watch of peers.values()) clearTimeout(watch.timer);
    peers.clear();
  };
  return { watchRead, clear };
}

// ../../packages/agent-net-protocol/src/sharingOrigins.ts
function stripTrailingSlashes(value) {
  let end = value.length;
  while (end > 0 && value.charCodeAt(end - 1) === 47) end--;
  return value.slice(0, end);
}

// ../../packages/agent-net-protocol/src/mediaRoute.ts
var MEDIA_PLAINTEXT_CHUNK_BYTES = 1024 * 1024;
var MEDIA_ENCRYPTED_HEADER_BYTES = 221;
var MEDIA_TRANSFER_DIRECT = "direct-v1";
var MEDIA_TRANSFER_HEADER = "x-agent-net-media-transfer";
function directMediaRequestValid(value) {
  if (!value || typeof value !== "object") return false;
  const request = value;
  if (!["GET", "PUT", "POST"].includes(request.method) || typeof request.url !== "string" || request.url.length > 4096 || !Number.isSafeInteger(request.expiresAt) || !request.headers || typeof request.headers !== "object" || Array.isArray(request.headers)) return false;
  const headers = Object.entries(request.headers);
  if (headers.length > 16 || !headers.every(([name, header]) => /^[A-Za-z0-9-]{1,64}$/.test(name) && typeof header === "string" && header.length <= 1024 && !/[\r\n]/.test(header) && !["authorization", "cookie", "host"].includes(name.toLowerCase()))) return false;
  try {
    const url = new URL(request.url);
    return (url.protocol === "https:" || url.protocol === "http:") && !url.username && !url.password && !url.hash;
  } catch {
    return false;
  }
}
var DIRECT_ACCELERATE_PREFERENCE_TTL_MS = 30 * 6e4;
var DIRECT_READ_HEDGE_DELAY_MS = 1500;
var DIRECT_UPLOAD_DEFAULT_TIMEOUT_MS = 6e5;
var DIRECT_UPLOAD_FALLBACK_TIMEOUT_MS = 6e4;
var DIRECT_UPLOAD_PRIMARY_CUTOFF_MIN_MS = 6e3;
var DIRECT_UPLOAD_PRIMARY_CUTOFF_MAX_MS = 3e4;
var DIRECT_UPLOAD_SLOW_FLOOR_BYTES_PER_SEC = 128 * 1024;
var DIRECT_UPLOAD_SLOW_SAMPLE_MIN_MS = 2500;
var DIRECT_UPLOAD_PROBE_THRESHOLD_BYTES = 2 * MEDIA_PLAINTEXT_CHUNK_BYTES;
var DIRECT_UPLOAD_PROBE_CHUNK_BYTES = MEDIA_ENCRYPTED_HEADER_BYTES + MEDIA_PLAINTEXT_CHUNK_BYTES + 16;
function isAllowedDirectProtocol(url, allowHttp) {
  try {
    const parsed = new URL(url);
    return parsed.protocol === "https:" || allowHttp && parsed.protocol === "http:";
  } catch {
    return false;
  }
}
function parseDirectMediaGrant(value, allowHttp) {
  const envelope = value && typeof value === "object" ? value : null;
  if (!envelope || !directMediaRequestValid(envelope.request)) throw new Error("INVALID_DIRECT_MEDIA_REQUEST");
  if (!isAllowedDirectProtocol(envelope.request.url, allowHttp)) throw new Error("INSECURE_DIRECT_MEDIA_REQUEST");
  const request = envelope.request;
  const candidate = envelope.accelerate;
  if (directMediaRequestValid(candidate) && isAllowedDirectProtocol(candidate.url, allowHttp) && candidate.method === request.method && candidate.url !== request.url) {
    return {
      request,
      accelerate: candidate,
      ...envelope.preferAccelerate === true ? { preferAccelerate: true } : {}
    };
  }
  return { request };
}
function directUploadPrimaryCutoffMs(bytes) {
  const scaled = Math.ceil(Math.max(1, bytes) / DIRECT_UPLOAD_SLOW_FLOOR_BYTES_PER_SEC) * 1e3;
  return Math.min(DIRECT_UPLOAD_PRIMARY_CUTOFF_MAX_MS, Math.max(DIRECT_UPLOAD_PRIMARY_CUTOFF_MIN_MS, scaled));
}
function isSlowDirectUpload(bytes, elapsedMs) {
  if (elapsedMs < DIRECT_UPLOAD_SLOW_SAMPLE_MIN_MS) return false;
  return bytes * 1e3 / elapsedMs < DIRECT_UPLOAD_SLOW_FLOOR_BYTES_PER_SEC;
}
var DirectMediaRouteState = class {
  constructor(now2 = Date.now) {
    __publicField(this, "now", now2);
    __publicField(this, "accelerateUntil", 0);
    __publicField(this, "suppressAccelerateUntil", 0);
    __publicField(this, "primaryCalibrated", false);
    __publicField(this, "resetGeneration", 0);
  }
  get generation() {
    return this.resetGeneration;
  }
  prefersAccelerate(serverHint = false) {
    const current = this.now();
    if (current < this.suppressAccelerateUntil) return false;
    if (current < this.accelerateUntil) return true;
    return serverHint === true;
  }
  shouldProbeFirstChunk(serverHint = false) {
    return !this.primaryCalibrated && !this.prefersAccelerate(serverHint);
  }
  preferAccelerate() {
    this.accelerateUntil = this.now() + DIRECT_ACCELERATE_PREFERENCE_TTL_MS;
    this.suppressAccelerateUntil = 0;
    this.primaryCalibrated = false;
  }
  noteAccelerateHealthy() {
    const current = this.now();
    if (current < this.accelerateUntil) {
      this.accelerateUntil = current + DIRECT_ACCELERATE_PREFERENCE_TTL_MS;
    }
    this.suppressAccelerateUntil = 0;
  }
  notePrimaryHealthy() {
    this.primaryCalibrated = true;
    this.accelerateUntil = 0;
  }
  notePrimarySlow() {
    if (this.now() < this.suppressAccelerateUntil) {
      this.primaryCalibrated = true;
      return;
    }
    this.preferAccelerate();
  }
  notePrimaryUploadOutcome(bytes, elapsedMs, hasAccelerate) {
    if (hasAccelerate && isSlowDirectUpload(bytes, elapsedMs)) {
      this.notePrimarySlow();
      return;
    }
    this.notePrimaryHealthy();
  }
  clearAccelerate() {
    this.accelerateUntil = 0;
    this.suppressAccelerateUntil = this.now() + DIRECT_ACCELERATE_PREFERENCE_TTL_MS;
  }
  reset() {
    this.accelerateUntil = 0;
    this.suppressAccelerateUntil = 0;
    this.primaryCalibrated = false;
    this.resetGeneration += 1;
  }
};

// ../../packages/agent-net-protocol/src/clockOffset.ts
var AGENT_NET_CLOCK_OFFSET_ENABLE_MS = 3e4;
var AGENT_NET_CLOCK_OFFSET_CLEAR_MS = 15e3;
var MAX_CLOCK_OFFSET_ENTRIES = 64;
function normalizeAgentNetClockOffsetKey(base) {
  const trimmed = stripTrailingSlashes(base.trim());
  try {
    const url = new URL(trimmed);
    const pathname = stripTrailingSlashes(url.pathname);
    return pathname && pathname !== "/" ? url.origin + pathname : url.origin;
  } catch {
    return trimmed;
  }
}
function extractDateHeader(headers) {
  if (!headers) return null;
  if (typeof headers.get === "function") {
    const value = headers.get("date");
    return typeof value === "string" && value.trim() ? value : null;
  }
  const record = headers;
  const raw = record.date ?? record.Date;
  if (typeof raw === "string" && raw.trim()) return raw;
  if (Array.isArray(raw) && typeof raw[0] === "string" && raw[0].trim()) return raw[0];
  return null;
}
var AgentNetClockOffsetStore = class {
  constructor(now2 = () => Date.now()) {
    __publicField(this, "now", now2);
    __publicField(this, "offsets", /* @__PURE__ */ new Map());
  }
  size() {
    return this.offsets.size;
  }
  offsetMs(base) {
    const key2 = normalizeAgentNetClockOffsetKey(base);
    const existing = this.offsets.get(key2);
    if (existing === void 0) return 0;
    this.offsets.delete(key2);
    this.offsets.set(key2, existing);
    return existing;
  }
  proofNow(base, now2 = this.now()) {
    return now2 + this.offsetMs(base);
  }
  hasDiverged(base, signedOffsetMs) {
    return Math.abs(this.offsetMs(base) - signedOffsetMs) > AGENT_NET_CLOCK_OFFSET_CLEAR_MS;
  }
  seed(base, offsetMs) {
    if (!Number.isFinite(offsetMs)) return;
    const key2 = normalizeAgentNetClockOffsetKey(base);
    const normalized = Math.trunc(offsetMs);
    if (normalized === 0) {
      this.offsets.delete(key2);
      return;
    }
    this.write(key2, normalized);
  }
  syncFromDateHeader(base, rawDate, signedOffsetMs, now2 = this.now()) {
    const current = this.offsetMs(base);
    const baseline = signedOffsetMs ?? current;
    if (!rawDate) return Math.abs(current - baseline) > AGENT_NET_CLOCK_OFFSET_CLEAR_MS;
    const serverMs = Date.parse(rawDate);
    if (!Number.isFinite(serverMs) || serverMs <= 0) {
      return Math.abs(current - baseline) > AGENT_NET_CLOCK_OFFSET_CLEAR_MS;
    }
    const delta = Math.trunc(serverMs - now2);
    const absDelta = Math.abs(delta);
    let nextOffset;
    if (absDelta > AGENT_NET_CLOCK_OFFSET_ENABLE_MS) {
      nextOffset = delta;
    } else if (absDelta <= AGENT_NET_CLOCK_OFFSET_CLEAR_MS) {
      nextOffset = 0;
    } else {
      nextOffset = Math.abs(delta - current) > AGENT_NET_CLOCK_OFFSET_CLEAR_MS ? 0 : current;
    }
    const key2 = normalizeAgentNetClockOffsetKey(base);
    if (nextOffset === 0) {
      this.offsets.delete(key2);
    } else {
      this.write(key2, nextOffset);
    }
    return Math.abs(nextOffset - baseline) > AGENT_NET_CLOCK_OFFSET_CLEAR_MS;
  }
  clear() {
    this.offsets.clear();
  }
  write(key2, offsetMs) {
    if (this.offsets.has(key2)) {
      this.offsets.delete(key2);
    } else if (this.offsets.size >= MAX_CLOCK_OFFSET_ENTRIES) {
      const oldest = this.offsets.keys().next().value;
      if (oldest !== void 0) this.offsets.delete(oldest);
    }
    this.offsets.set(key2, offsetMs);
  }
};
var sharedAgentNetClockOffsets = new AgentNetClockOffsetStore();
function syncAgentNetClockOffset(base, rawDate, signedOffsetMs, now2 = Date.now()) {
  return sharedAgentNetClockOffsets.syncFromDateHeader(base, rawDate, signedOffsetMs, now2);
}

// ../../packages/agent-net-protocol/src/index.ts
var MAX_FRAME_BYTES2 = 64 * 1024;
var MAX_CONTROL_BYTES = 1024 * 1024;
var MAX_MEDIA_OBJECT_BYTES = 2 * 1024 * 1024 * 1024 + MAX_FRAME_BYTES2;
var MAX_MEDIA_BINARY_CHUNK_BYTES = 8 * 1024 * 1024;
function buildAgentNetMediaKey(value) {
  let key2 = `agent-net-v3/${value.slot}/${encodeURIComponent(value.networkId)}/${value.grantId ?? "-"}/${value.id}/${value.headerSha256}/${encodeURIComponent(value.contentType)}`;
  if (value.sharedTask) {
    const { sharedTaskId, deviceId } = value.sharedTask;
    if (![sharedTaskId, deviceId].every((id) => /^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$/.test(id))) throw new Error("INVALID_MEDIA_SCOPE");
    const receipt = Array.from(key2, (c) => c.charCodeAt(0).toString(16).padStart(2, "0")).join("");
    key2 = `cindy/device-link/shared-task/${sharedTaskId}/${deviceId}/an3-${receipt}`;
  }
  if (!parseAgentNetMediaKey(key2)) throw new Error("INVALID_MEDIA_KEY");
  return key2;
}
function parseAgentNetMediaKey(key2) {
  if (key2.length > 4096) return null;
  let sharedTask;
  const scoped = /^cindy\/device-link\/shared-task\/([A-Za-z0-9][A-Za-z0-9._:-]{0,127})\/([A-Za-z0-9][A-Za-z0-9._:-]{0,127})\/an3-((?:[0-9a-f]{2})+)$/.exec(key2);
  if (scoped) {
    const bytes = scoped[3].match(/../g).map((pair) => parseInt(pair, 16));
    if (bytes.some((value) => value < 33 || value > 126)) return null;
    key2 = String.fromCharCode(...bytes);
    sharedTask = { sharedTaskId: scoped[1], deviceId: scoped[2] };
  }
  const match = /^agent-net-v3\/([0-9a-f-]{36})\/([^/]{1,384})\/(-|[0-9a-f-]{36})\/([0-9a-f-]{36})\/([0-9a-f]{64})\/([^/]{1,512})$/.exec(key2);
  if (!match) return null;
  try {
    const contentType = decodeURIComponent(match[6]), networkId = decodeURIComponent(match[2]);
    if (!ID_PATTERN2.test(networkId)) return null;
    if (!/^[A-Za-z0-9!#$&^_.+-]+\/[A-Za-z0-9!#$&^_.+-]+(?:;[\x20-\x7e]*)?$/.test(contentType) || contentType.length > 128) return null;
    return {
      slot: match[1],
      networkId,
      ...match[3] !== "-" ? { grantId: match[3] } : {},
      id: match[4],
      headerSha256: match[5],
      contentType,
      ...sharedTask ? { sharedTask } : {}
    };
  } catch {
    return null;
  }
}
var MEDIA_NETWORK_QUOTA_BYTES = 8 * 1024 * 1024 * 1024;
var CERT_LIFETIME_MS = 14 * 24 * 60 * 60 * 1e3;
var PRIVATE_MEMBERSHIP_EXPIRES_AT = Number.MAX_SAFE_INTEGER;
var MAX_GRANT_LIFETIME_MS = 30 * 60 * 1e3;
var ID_PATTERN2 = /^[A-Za-z0-9][A-Za-z0-9._:@/-]{0,127}$/;
var KEY_PATTERN = /^[A-Za-z0-9_-]{43}$/;
var INSTANCE_HEADER = "x-agent-net-instance";
var RECONNECT_NOTICE = "reconnect";
function delegationPrincipalMatches(a2, b) {
  return a2.id === b.id && a2.kind === b.kind && a2.networkId === b.networkId && a2.resourceId === b.resourceId && a2.hostDeviceId === b.hostDeviceId && a2.guestDeviceId === b.guestDeviceId && a2.guestSigningKey === b.guestSigningKey && a2.guestTransportKey === b.guestTransportKey && a2.issuerCertificate.signingKey === b.issuerCertificate.signingKey && a2.issuerCertificate.transportKey === b.issuerCertificate.transportKey && a2.scope?.memberId === b.scope?.memberId && a2.scope?.guestSubject === b.scope?.guestSubject && a2.scope?.memberVersion === b.scope?.memberVersion;
}
function delegationEndpointCertificate(d, deviceId, now2 = Date.now()) {
  if (deviceId === d.hostDeviceId) return d.issuerCertificate;
  return d.executors?.find((e) => e.certificate.deviceId === deviceId && e.expiresAt > now2)?.certificate;
}
function delegationVisibleTo(d, identity, own) {
  if (own) return delegationPrincipalMatches(d, own) && d.guestDeviceId === identity.deviceId && d.guestSigningKey === identity.signingKey && d.guestTransportKey === identity.transportKey;
  const endpoint3 = delegationEndpointCertificate(d, identity.deviceId);
  return endpoint3?.signingKey === identity.signingKey && endpoint3.transportKey === identity.transportKey;
}
function delegationRequestPolicyValid(value, host, now2 = Date.now()) {
  if (!value || typeof value !== "object" || Array.isArray(value)) return false;
  const r = value;
  const id = (v) => typeof v === "string" && ID_PATTERN2.test(v);
  const key2 = (v) => typeof v === "string" && KEY_PATTERN.test(v) && /[AEIMQUYcgkosw048]$/.test(v);
  return Object.keys(r).length === 11 && id(r.id) && (r.kind === "shared-task" || r.kind === "provider-share" || r.kind === "device-share") && r.hostDeviceId === host.deviceId && r.networkId === host.networkId && id(r.resourceId) && id(r.guestDeviceId) && key2(r.guestSigningKey) && key2(r.guestTransportKey) && delegationScopeValid(r.scope) && Number.isSafeInteger(r.requestedAt) && r.requestedAt >= 0 && r.requestedAt <= now2 + 3e4 && Number.isSafeInteger(r.expiresAt) && r.expiresAt > now2 && r.expiresAt > r.requestedAt && r.expiresAt - r.requestedAt <= MAX_GRANT_LIFETIME_MS;
}
function delegationScopeValid(value) {
  if (!value || typeof value !== "object" || Array.isArray(value)) return false;
  const s = value;
  return Object.keys(s).length === 3 && typeof s.memberId === "string" && ID_PATTERN2.test(s.memberId) && typeof s.guestSubject === "string" && ID_PATTERN2.test(s.guestSubject) && Number.isSafeInteger(s.memberVersion) && s.memberVersion >= 1;
}
var STUN_HOST_LABEL = /^[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?$/;
function isAgentNetStunHost(value) {
  if (typeof value !== "string" || value.length === 0 || value.length > 253) return false;
  const labels = value.split(".");
  if (!labels.every((label) => STUN_HOST_LABEL.test(label))) return false;
  if (!labels.every((label) => /^\d+$/.test(label))) return true;
  return labels.length === 4 && labels.every((label) => Number(label) <= 255 && (label === "0" || !label.startsWith("0")));
}
function agentNetStunServer(apiBase, info) {
  if (!info || typeof info !== "object") return null;
  const { udpPort, stunHost } = info;
  if (typeof udpPort !== "number" || !Number.isInteger(udpPort) || udpPort < 1 || udpPort > 65535) return null;
  if (isAgentNetStunHost(stunHost)) return stunHost + ":" + udpPort;
  try {
    return new URL(apiBase).hostname + ":" + udpPort;
  } catch {
    return null;
  }
}
function certificatePayload(c) {
  return JSON.stringify([
    "cindy-agent-net/certificate/2",
    c.v,
    c.networkId,
    c.subject,
    c.deviceId,
    c.signingKey,
    c.transportKey,
    c.role,
    c.issuedAt,
    c.expiresAt,
    c.serial
  ]);
}
function certificatePolicyValid(value, now2 = Date.now()) {
  if (!value || typeof value !== "object") return false;
  const c = value;
  const id = (v) => typeof v === "string" && ID_PATTERN2.test(v);
  const key2 = (v) => typeof v === "string" && KEY_PATTERN.test(v) && /[AEIMQUYcgkosw048]$/.test(v);
  const time2 = (v) => Number.isSafeInteger(v) && Number(v) >= 0;
  return Object.keys(c).length === 11 && c.v === 2 && id(c.networkId) && id(c.subject) && id(c.deviceId) && id(c.serial) && key2(c.signingKey) && key2(c.transportKey) && ["owner", "member"].includes(c.role) && time2(c.issuedAt) && time2(c.expiresAt) && c.issuedAt <= now2 + 3e4 && c.expiresAt > now2 && c.expiresAt > c.issuedAt && (c.networkId.startsWith("private:") || c.expiresAt - c.issuedAt <= CERT_LIFETIME_MS) && typeof c.signature === "string";
}
function guestRequestPath(path, networkId, delegationId) {
  return JSON.stringify(["cindy-agent-net/guest-request/2", path, networkId, delegationId]);
}
function requestPayload(method, path, bodyHash, p2) {
  return JSON.stringify(["cindy-agent-net/request/2", method.toUpperCase(), path, bodyHash, p2.at, p2.nonce]);
}
function encodeDatagrams(deviceId, datagrams) {
  if (!ID_PATTERN2.test(deviceId)) throw new Error("INVALID_DATAGRAM_FRAME");
  const id = Uint8Array.from(deviceId, (character) => character.charCodeAt(0));
  if (!ID_PATTERN2.test(deviceId) || id.length > 255 || datagrams.length === 0) throw new Error("INVALID_DATAGRAM_FRAME");
  let size = 2 + id.length;
  for (const packet of datagrams) {
    if (packet.length === 0 || packet.length > 65507) throw new Error("INVALID_DATAGRAM_FRAME");
    size += 2 + packet.length;
  }
  if (size > MAX_FRAME_BYTES2) throw new Error("INVALID_DATAGRAM_FRAME");
  const frame = new Uint8Array(size);
  frame[0] = 1;
  frame[1] = id.length;
  frame.set(id, 2);
  let at2 = 2 + id.length;
  for (const packet of datagrams) {
    frame[at2++] = packet.length >>> 8;
    frame[at2++] = packet.length & 255;
    frame.set(packet, at2);
    at2 += packet.length;
  }
  return frame;
}
function decodeDatagrams(frame) {
  if (frame.length < 5 || frame.length > MAX_FRAME_BYTES2 || frame[0] !== 1 || frame[1] === 0) return null;
  let at2 = 2 + frame[1];
  if (at2 >= frame.length) return null;
  const encodedId = frame.subarray(2, at2);
  if (encodedId.some((byte) => byte > 127)) return null;
  const deviceId = String.fromCharCode(...encodedId);
  if (!ID_PATTERN2.test(deviceId)) return null;
  const datagrams = [];
  while (at2 < frame.length) {
    if (at2 + 2 > frame.length) return null;
    const length = frame[at2] * 256 + frame[at2 + 1];
    at2 += 2;
    if (length === 0 || length > 65507 || at2 + length > frame.length) return null;
    datagrams.push(frame.subarray(at2, at2 + length));
    at2 += length;
  }
  return datagrams.length ? { deviceId, datagrams } : null;
}

// ../../packages/agent-net/src/nativeMedia.ts
function check(options, engine) {
  if (options.binding !== void 0 && !/^[\x21-\x7e]{1,256}$/.test(options.binding)) throw new Error("INVALID_MEDIA_BINDING");
  if (options.signal?.aborted) throw new Error("MEDIA_CANCELLED");
  options.assertCurrent?.();
  engine.assertCurrent?.();
}
function sessionValid(value, size) {
  return Number.isSafeInteger(value.id) && value.id > 0 && Number.isSafeInteger(value.size) && value.size >= 0 && value.size <= 2 * 1024 * 1024 * 1024 && (size === void 0 || value.size === size) && value.encryptedSize === MEDIA_ENCRYPTED_HEADER_BYTES + value.size + Math.ceil(value.size / MEDIA_PLAINTEXT_CHUNK_BYTES) * 16 && value.encryptedSize <= MAX_MEDIA_OBJECT_BYTES && /^[a-f0-9]{64}$/.test(value.headerSha256);
}
async function uploadNativeMedia(api, engine, recipient, recipientKey, size, read, options = {}) {
  check(options, engine);
  const session = await engine.command({ op: "mediaCreateUpload", recipientKey, size, ...options.binding ? { binding: options.binding } : {} });
  let id;
  try {
    check(options, engine);
    if (!sessionValid(session, size)) throw new Error("INVALID_MEDIA_SESSION");
    if (options.binding !== void 0 && session.binding !== options.binding) throw new Error("AGENT_NET_NATIVE_UPDATE_REQUIRED");
    const created = api.createMedia ? await api.createMedia(recipient, session.encryptedSize, options.signal) : await api.request("POST", "/media", { recipient, size: session.encryptedSize, chunkFormat: "binary-v1" }, { signal: options.signal });
    id = created.id;
    check(options, engine);
    if (!/^[a-f0-9-]{36}$/.test(id) || !Number.isSafeInteger(created.chunkBytes) || created.chunkBytes < MEDIA_PLAINTEXT_CHUNK_BYTES + 16 || created.chunkBytes > MAX_MEDIA_BINARY_CHUNK_BYTES) throw new Error("MEDIA_STREAM_UNSUPPORTED");
    let batch = [fromBase64Url(session.header)], batchBytes = MEDIA_ENCRYPTED_HEADER_BYTES, queued = 0, written = 0;
    let inFlight = null;
    let inFlightError = null;
    const drainInFlight = async () => {
      if (!inFlight) return;
      const pending = inFlight;
      inFlight = null;
      await pending;
      if (inFlightError !== null) {
        const error = inFlightError;
        inFlightError = null;
        throw error;
      }
    };
    const flush = async (plaintextEnd) => {
      await drainInFlight();
      check(options, engine);
      if (!queued && size) options.onProgress?.(0, size);
      const body = concatBytes(batch);
      const offset = queued;
      queued += batchBytes;
      batch = [];
      batchBytes = 0;
      const pending = (async () => {
        const response = await api.putMediaChunk(id, offset, body, options.signal, () => check(options, engine));
        check(options, engine);
        written += body.length;
        if (response.received !== written) throw new Error("MEDIA_OFFSET_MISMATCH");
        if (plaintextEnd) options.onProgress?.(plaintextEnd, size);
      })();
      inFlight = pending.catch((error) => {
        inFlightError = error;
      });
    };
    try {
      for (let offset = 0; offset < size; offset += MEDIA_PLAINTEXT_CHUNK_BYTES) {
        check(options, engine);
        if (inFlightError !== null) await drainInFlight();
        const plain = await read(offset, Math.min(MEDIA_PLAINTEXT_CHUNK_BYTES, size - offset));
        check(options, engine);
        if (plain.length !== Math.min(MEDIA_PLAINTEXT_CHUNK_BYTES, size - offset)) throw new Error("MEDIA_SOURCE_CHANGED");
        const encoded = await engine.command({ op: "mediaEncrypt", id: session.id, data: toBase64Url(plain) });
        check(options, engine);
        const cipher = fromBase64Url(encoded);
        if (cipher.length !== plain.length + 16) throw new Error("INVALID_MEDIA_CHUNK");
        const limit = api.directUploadChunkLimit ? api.directUploadChunkLimit(id, created.chunkBytes, session.encryptedSize, queued) : created.chunkBytes;
        if (batchBytes + cipher.length > limit) await flush(offset);
        batch.push(cipher);
        batchBytes += cipher.length;
      }
      if (batchBytes) await flush(size);
      await drainInFlight();
    } catch (error) {
      const pending = inFlight;
      if (pending) await pending.catch(() => void 0);
      throw error;
    }
    if (written !== session.encryptedSize) throw new Error("MEDIA_SIZE_MISMATCH");
    const finished = await engine.command({ op: "mediaFinish", id: session.id });
    check(options, engine);
    if (!/^[a-f0-9]{64}$/.test(finished.sha256)) throw new Error("INVALID_MEDIA_HASH");
    return { id, sha256: finished.sha256, headerSha256: session.headerSha256 };
  } catch (error) {
    if (id) {
      const controller = new AbortController(), timer = setTimeout(() => controller.abort(), 3e3);
      try {
        await api.request("DELETE", "/media/" + id, void 0, { signal: controller.signal });
      } catch {
      } finally {
        clearTimeout(timer);
      }
    }
    throw error;
  } finally {
    await engine.command({ op: "mediaClose", id: session.id }).catch(() => void 0);
  }
}
async function range(api, engine, id, start, end, total, options, progress) {
  check(options, engine);
  const consume = async (response, onByteProgress) => {
    check(options, engine);
    const match = /^bytes (\d+)-(\d+)\/(\d+)$/.exec(response.headers.get("content-range") ?? "");
    if (response.status !== 206 || !match || Number(match[1]) !== start || Number(match[2]) !== end || !Number.isSafeInteger(Number(match[3])) || Number(match[3]) > MAX_MEDIA_OBJECT_BYTES || total !== void 0 && Number(match[3]) !== total) {
      await response.body?.cancel();
      throw new Error("INVALID_MEDIA_RANGE");
    }
    const needed = end - start + 1, reader = response.body?.getReader?.();
    let bytes;
    if (reader) {
      bytes = new Uint8Array(needed);
      let received = 0;
      try {
        for (; ; ) {
          const chunk = await reader.read();
          check(options, engine);
          if (chunk.done) break;
          if (received + chunk.value.length > needed) throw new Error("INVALID_MEDIA_CHUNK");
          bytes.set(chunk.value, received);
          received += chunk.value.length;
          if (chunk.value.length) {
            onByteProgress?.(chunk.value.length);
            progress?.(received);
          }
        }
        if (received !== needed) throw new Error("MEDIA_INCOMPLETE");
      } finally {
        await reader.cancel().catch(() => void 0);
        reader.releaseLock();
      }
    } else {
      bytes = new Uint8Array(await response.arrayBuffer());
      check(options, engine);
    }
    if (bytes.length !== needed) throw new Error("MEDIA_INCOMPLETE");
    return { bytes, total: Number(match[3]) };
  };
  const requestRange = `bytes=${start}-${end}`;
  return api.withMediaResponse(id, requestRange, consume, options.signal);
}
async function openNativeMediaReader(api, engine, id, headerSha256, options = {}) {
  const currentApi = () => typeof api === "function" ? api() : api;
  const first = await range(currentApi(), engine, id, 0, MEDIA_ENCRYPTED_HEADER_BYTES - 1, void 0, options);
  const session = await engine.command({
    op: "mediaOpen",
    header: toBase64Url(first.bytes),
    headerSha256,
    ...options.binding ? { binding: options.binding } : {}
  });
  let closed = false;
  const blocks = /* @__PURE__ */ new Map();
  const close = async () => {
    if (closed) return;
    closed = true;
    for (const block of blocks.values()) block.fill(0);
    blocks.clear();
    await engine.command({ op: "mediaClose", id: session.id }).catch(() => void 0);
  };
  try {
    check(options, engine);
    if (!sessionValid(session) || session.encryptedSize !== first.total) throw new Error("INVALID_MEDIA_HEADER");
    if (options.binding !== void 0 && session.binding !== options.binding) throw new Error("AGENT_NET_NATIVE_UPDATE_REQUIRED");
    return { size: session.size, close, async read(start, requestedEnd, write, activity) {
      if (closed) throw new Error("MEDIA_CLOSED");
      check(options, engine);
      if (session.size === 0 && start === 0 && requestedEnd === -1) return { size: 0, start: 0, end: -1 };
      const end = Math.min(requestedEnd, session.size - 1);
      if (!Number.isSafeInteger(start) || !Number.isSafeInteger(end) || start < 0 || end < start || start >= session.size) throw new Error("INVALID_MEDIA_RANGE");
      activity?.("active");
      let received = 0;
      const readOptions = activity?.signal ? { ...options, signal: activity.signal } : options;
      for (let index = Math.floor(start / MEDIA_PLAINTEXT_CHUNK_BYTES); index <= Math.floor(end / MEDIA_PLAINTEXT_CHUNK_BYTES); index++) {
        const plainSize = Math.min(MEDIA_PLAINTEXT_CHUNK_BYTES, session.size - index * MEDIA_PLAINTEXT_CHUNK_BYTES), cipherStart = MEDIA_ENCRYPTED_HEADER_BYTES + index * (MEDIA_PLAINTEXT_CHUNK_BYTES + 16);
        let plain = blocks.get(index);
        if (!plain) {
          const encrypted = await range(
            currentApi(),
            engine,
            id,
            cipherStart,
            cipherStart + plainSize + 15,
            session.encryptedSize,
            readOptions,
            (bytes) => activity?.("active", received + bytes)
          );
          const decoded = await engine.command({ op: "mediaDecrypt", id: session.id, index, data: toBase64Url(encrypted.bytes) });
          check(options, engine);
          if (closed) throw new Error("MEDIA_CLOSED");
          plain = fromBase64Url(decoded);
          if (plain.length !== plainSize) throw new Error("INVALID_MEDIA_CHUNK");
          const old = blocks.get(index);
          if (old) old.fill(0);
          blocks.set(index, plain);
          while (blocks.size > 2) {
            const first2 = blocks.keys().next().value;
            blocks.get(first2).fill(0);
            blocks.delete(first2);
          }
        }
        received += plainSize + 16;
        activity?.("active", received);
        const from = Math.max(0, start - index * MEDIA_PLAINTEXT_CHUNK_BYTES), to = Math.min(plain.length, end - index * MEDIA_PLAINTEXT_CHUNK_BYTES + 1);
        await write(plain.slice(from, to), Math.max(start, index * MEDIA_PLAINTEXT_CHUNK_BYTES) - start);
        check(options, engine);
        options.onProgress?.(Math.min(end - start + 1, index * MEDIA_PLAINTEXT_CHUNK_BYTES + to - start), end - start + 1);
      }
      return { size: session.size, start, end };
    } };
  } catch (error) {
    await close();
    throw error;
  }
}

// ../../packages/agent-net/src/socketEvents.ts
var SocketEvents = class {
  constructor() {
    __publicField(this, "listeners", /* @__PURE__ */ new Map());
  }
  on(event, listener) {
    let set = this.listeners.get(event);
    if (!set) this.listeners.set(event, set = /* @__PURE__ */ new Set());
    set.add(listener);
    return this;
  }
  once(event, listener) {
    const wrapped = (...args) => {
      this.off(event, wrapped);
      listener(...args);
    };
    return this.on(event, wrapped);
  }
  off(event, listener) {
    this.listeners.get(event)?.delete(listener);
    return this;
  }
  removeListener(event, listener) {
    return this.off(event, listener);
  }
  removeAllListeners(event) {
    if (event === void 0) this.listeners.clear();
    else this.listeners.delete(event);
    return this;
  }
  emit(event, ...args) {
    const set = this.listeners.get(event);
    for (const listener of [...set ?? []]) listener(...args);
    return !!set?.size;
  }
};

// ../../packages/agent-net/src/scopedRoutes.ts
function delegatedPeerKey(d, remote, deviceId) {
  try {
    if (d.kind === "device-share") {
      if (!d.scope || d.executors !== void 0 || remote === "host" && deviceId !== d.hostDeviceId) return null;
      return remote === "host" ? deviceShareHostPeer(d.resourceId, deviceId) : deviceShareGuestPeer(d.resourceId, d.scope.memberId, d.guestDeviceId);
    }
    if (remote === "host") return d.kind === "shared-task" ? sharedTaskHostPeer(d.resourceId, deviceId) : providerShareHostPeer(d.resourceId, deviceId);
    if (!d.scope) return null;
    return d.kind === "shared-task" ? sharedTaskGuestPeer(d.resourceId, d.scope.memberId, d.guestDeviceId) : providerShareGuestPeer(d.resourceId, d.scope.memberId, d.guestDeviceId);
  } catch {
    return null;
  }
}
function delegatedPeerTarget(d, peer, localRole) {
  if (d.kind === "device-share" && d.executors !== void 0) return null;
  const p2 = d.kind === "device-share" ? parseDeviceSharePeer(peer) : d.kind === "shared-task" ? parseSharedTaskPeer(peer) : parseProviderSharePeer(peer);
  const resourceId = p2 && ("sharedTaskId" in p2 ? p2.sharedTaskId : p2.shareId);
  if (!p2 || !d.scope || resourceId !== d.resourceId || p2.role === localRole) return null;
  if (localRole === "guest") {
    const endpoint3 = delegationEndpointCertificate(d, p2.deviceId);
    return endpoint3 ? { relayId: p2.deviceId, transportKey: endpoint3.transportKey, delegation: d } : null;
  }
  return p2.role === "guest" && p2.memberId === d.scope.memberId && p2.deviceId === d.guestDeviceId ? { relayId: "guest:" + d.id, transportKey: d.guestTransportKey, delegation: d } : null;
}
var guestKinds = /* @__PURE__ */ new Set(["link-open", "link-close", "invoke", "push"]);
var hostKinds = /* @__PURE__ */ new Set(["link-accept", "link-close", "invoke-result", "push"]);
function guestAck(value) {
  const frame = value;
  if (!frame || typeof frame !== "object" || Array.isArray(frame) || "__cindyDeviceLinkTransport" in frame || frame.channel !== "__cindy/device-link/transport-ack") return false;
  const ack = frame.payload;
  return !!ack && typeof ack === "object" && !Array.isArray(ack) && typeof ack.streamId === "string" && Number.isSafeInteger(ack.ackSeq) && Number(ack.ackSeq) >= 0 && (ack.linkRequestId === void 0 || typeof ack.linkRequestId === "string" && ack.linkRequestId.length >= 1 && ack.linkRequestId.length <= 256);
}
function delegatedScope(delegation, frame) {
  const { sharedTask, providerShare, deviceShare } = frame;
  if ([sharedTask, providerShare, deviceShare].filter((s) => s !== void 0).length !== 1) return null;
  if (delegation.kind === "shared-task") {
    const scope2 = parseSharedTaskScope(sharedTask);
    return scope2?.sharedTaskId === delegation.resourceId ? scope2 : null;
  }
  if (delegation.kind === "device-share" && delegation.executors !== void 0) return null;
  const scope = parseProviderShareScope(delegation.kind === "provider-share" ? providerShare : deviceShare);
  return scope?.shareId === delegation.resourceId ? scope : null;
}
function scopedFrame(delegation, frame, sender, endpoint3 = delegation.hostDeviceId) {
  const member = delegation.scope;
  const device = delegation.kind === "device-share";
  if (!member || !delegationEndpointCertificate(delegation, endpoint3) || !(sender === "guest" ? guestKinds : hostKinds).has(frame.kind)) return null;
  const scope = delegatedScope(delegation, frame);
  if (!scope) return null;
  const toGuest = sender === "host";
  if (scope.target.role !== (toGuest ? "guest" : "host") || scope.target.role === "guest" && scope.target.memberId !== member.memberId || frame.dst !== (toGuest ? delegation.guestDeviceId : endpoint3) || (device || sender === "guest") && frame.kind === "push" && !guestAck(frame.payload)) return null;
  const guest = { role: "guest", memberId: member.memberId }, host = { role: "host" };
  const roles = { source: toGuest ? host : guest, target: toGuest ? guest : host };
  return {
    ...frame,
    src: toGuest ? endpoint3 : delegation.guestDeviceId,
    ...delegation.kind === "shared-task" ? { sharedTask: { sharedTaskId: delegation.resourceId, ...roles } } : { [device ? "deviceShare" : "providerShare"]: { shareId: delegation.resourceId, ...roles } }
  };
}
function frameMatchesDelegation(delegation, frame) {
  const scope = delegatedScope(delegation, frame);
  return !!delegation.scope && !!scope && scope.target.role === "guest" && scope.target.memberId === delegation.scope.memberId && frame.dst === delegation.guestDeviceId;
}

// ../../packages/agent-net/src/types.ts
var MAX_CHANNEL_PENDING_BYTES = 8 * 1024 * 1024;
var AGENT_NET_SESSION_V1 = "agent-net-session-v1";
var SESSION_LANE_KINDS = { control: 48, normal: 49, background: 50 };
var SESSION_LANE_PRIORITY = { control: "interactive", normal: "normal", background: "background" };
var MAX_EARLY_SESSION_BYTES = 16 * 1024 * 1024;
var AGENT_NET_SESSION_V2 = "agent-net-session-v2";
var SESSION_BODY_KIND = 51;
var SESSION_BODY_HEADER_BYTES = 5;
var EARLY_BODY_EVENT_BYTES = 64;
var DRAIN_LOW_WATER_BYTES = 128 * 1024;
var DEFAULT_DIAL_TIMEOUT_MS = 3e3;
var MAX_DIAL_TIMEOUT_MS = 3e4;
function dialTimeoutMs(requested) {
  return typeof requested === "number" && Number.isFinite(requested) && requested > 0 ? Math.min(MAX_DIAL_TIMEOUT_MS, Math.max(100, Math.round(requested))) : DEFAULT_DIAL_TIMEOUT_MS;
}
function isPrivateCandidateAddress(address) {
  if (address.includes(":")) return /^(::1?$|fe[89ab][0-9a-f]:|fc|fd)/i.test(address);
  const [a2, b] = address.split(".").map(Number);
  return a2 === 10 || a2 === 127 || a2 === 172 && b >= 16 && b < 32 || a2 === 192 && b === 168 || a2 === 100 && b >= 64 && b < 128 || a2 === 169 && b === 254;
}
function isUsableIpv6Candidate(address) {
  if (!address.includes(":") || address.includes("%")) return false;
  if (address === "::" || address === "::1") return false;
  if (/^(fe[89ab][0-9a-f]:|ff)/i.test(address)) return false;
  return true;
}
var EXPLICIT_VPN_ADDRESS = /^(100\.(?:6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.|fd7a:115c:a1e0:)/i;
var EXPLICIT_VPN_INTERFACE = /^(tailscale|wg|wireguard|zerotier|zt|wt\d+|vpn)/i;
var GENERIC_TUNNEL_INTERFACE = /^(utun|tun|tap)/i;
var VIRTUAL_BRIDGE_INTERFACE = /^(docker|br-|br\d|veth|vboxnet|vmnet|virbr|bridge|vEthernet)/i;
function isVpnInterfaceName(interfaceName) {
  return EXPLICIT_VPN_INTERFACE.test(interfaceName) || GENERIC_TUNNEL_INTERFACE.test(interfaceName);
}
function isVirtualBridgeInterfaceName(interfaceName) {
  return VIRTUAL_BRIDGE_INTERFACE.test(interfaceName);
}
function isVpnCandidate(address, interfaceName = "") {
  return EXPLICIT_VPN_ADDRESS.test(address) || isVpnInterfaceName(interfaceName);
}
function candidatePriorityRank(address, interfaceName = "") {
  if (EXPLICIT_VPN_ADDRESS.test(address) || EXPLICIT_VPN_INTERFACE.test(interfaceName)) return -2;
  if (GENERIC_TUNNEL_INTERFACE.test(interfaceName)) return -1;
  const priv = isPrivateCandidateAddress(address);
  const v6 = address.includes(":");
  if (priv && isVirtualBridgeInterfaceName(interfaceName)) return 4;
  if (!priv && !v6) return 0;
  if (!priv && v6) return 1;
  if (priv && !v6) return 2;
  return 3;
}
function shortPeerLogRef(deviceId) {
  const split = deviceId.lastIndexOf("-");
  if (split > 0 && split <= 48) {
    const tail = deviceId.slice(split + 1);
    if (/^[a-f\d]{16,}$/i.test(tail)) return deviceId.slice(0, split + 1) + tail.slice(0, 8);
  }
  return deviceId.slice(0, 8);
}
function classifyNatMapping(observations, localPort, localPortV6) {
  if (!observations.length) return { natMapping: "unknown", portPreserving: null };
  const v4 = observations.filter((entry) => !entry.address.includes(":"));
  const target = v4.length > 0 ? v4 : observations;
  const expectedLocalPort = v4.length > 0 ? localPort : localPortV6 ?? localPort;
  const ips = new Set(target.map((entry) => entry.address));
  const ports = new Set(target.map((entry) => entry.port));
  const portPreserving = typeof expectedLocalPort === "number" && expectedLocalPort > 0 ? target.every((entry) => entry.port === expectedLocalPort) : null;
  if (target.length === 1) return { natMapping: "single-server", portPreserving };
  if (ips.size > 1) return { natMapping: "multi-egress", portPreserving };
  if (ports.size > 1) return { natMapping: "symmetric", portPreserving: false };
  return { natMapping: "cone", portPreserving };
}
function formatTransportDiagnosticsLog(diagnostics) {
  return `agent-net nat=${diagnostics.natMapping} portPreserving=${diagnostics.portPreserving === null ? "unknown" : String(diagnostics.portPreserving)} stun=${diagnostics.stunResponses} portMap=${diagnostics.portMapped ?? "none"} candidates=public:${diagnostics.publicCandidates},local:${diagnostics.localCandidates}`;
}
function formatPeerRouteEventLog(peer, event) {
  const action = event.kind === "auto-switch" ? `auto-switch to=${event.to}` : `return-to-relay attempt=${event.attempt} offRelayMs=${Math.round(event.offRelayMs)}`;
  const parts = [`agent-net peer ${shortPeerLogRef(peer)} ${action}`];
  if (event.directRttMs !== null && Number.isFinite(event.directRttMs)) {
    parts.push(`directRtt=${Math.round(event.directRttMs)}ms`);
  }
  if (event.relayRttMs !== null && Number.isFinite(event.relayRttMs)) {
    parts.push(`relayRtt=${Math.round(event.relayRttMs)}ms`);
  }
  return parts.join(" ");
}
function formatPeerRelayDiagnosticsLog(info) {
  const parts = [
    `agent-net peer ${shortPeerLogRef(info.peer)} staying on relay`,
    `(reason=${info.reason}`
  ];
  if (typeof info.directRttMs === "number" && Number.isFinite(info.directRttMs)) {
    parts.push(`directRtt=${Math.round(info.directRttMs)}ms`);
  }
  if (typeof info.relayRttMs === "number" && Number.isFinite(info.relayRttMs)) {
    parts.push(`relayRtt=${Math.round(info.relayRttMs)}ms`);
  }
  parts.push(`peerCandidates=public:${info.peerPublicCandidates},local:${info.peerLocalCandidates}`);
  parts.push(`localCandidates=public:${info.localPublicCandidates},local:${info.localLocalCandidates})`);
  return parts.join(" ");
}
var ChannelEvents = class {
  constructor() {
    __publicField(this, "dataHandler", null);
    __publicField(this, "closeHandler", null);
    __publicField(this, "early", []);
    __publicField(this, "closedEarly", false);
    __publicField(this, "closed", false);
  }
  onData(handler) {
    this.dataHandler = handler;
    for (const [bytes, streamId] of this.early.splice(0)) handler(bytes, streamId);
  }
  onClose(handler) {
    this.closeHandler = handler;
    if (this.closedEarly) handler();
  }
  data(bytes, streamId) {
    if (this.dataHandler) this.dataHandler(bytes, streamId);
    else this.early.push([bytes, streamId]);
  }
  close() {
    if (this.closed) return;
    this.closed = true;
    if (this.closeHandler) this.closeHandler();
    else this.closedEarly = true;
  }
};

// ../../packages/agent-net/src/relayDialBudget.ts
var TIMEOUT_LADDER_MS = [3e3, 6e3, 1e4];
var HIGH_RTT_MS = 500;
var SLOW_RELAY_CONNECT_MS = 1e3;
var HANDSHAKE_ROUND_TRIPS = 4;
var RELAY_CONNECT_ROUND_TRIPS = 3;
var RECOVERY_WINDOW_MS = 3e4;
var MAX_UNMEASURED_TIMEOUT_MS = 2e4;
var MAX_PROBE_TIMEOUT_MS = 45e3;
var LONGEST_LADDER_TIMEOUT_MS = TIMEOUT_LADDER_MS[TIMEOUT_LADDER_MS.length - 1];
function relayDialBudget(evidence) {
  let basis = "default";
  let rttMs = null;
  const consider = (candidate, source) => {
    if (candidate === null || !Number.isFinite(candidate) || candidate < 0 || rttMs !== null && candidate <= rttMs) return;
    rttMs = Math.round(candidate);
    basis = source;
  };
  consider(evidence.relayRttMs, "relay-rtt");
  consider(evidence.peerRttMs, "peer-rtt");
  const measured = rttMs !== null;
  if (evidence.relayProbeAgeMs !== null && evidence.relayProbeAgeMs >= HIGH_RTT_MS) consider(evidence.relayProbeAgeMs, "unanswered-probe");
  if (!measured && evidence.relayConnectMs !== null && evidence.relayConnectMs >= SLOW_RELAY_CONNECT_MS) {
    consider(Math.max(HIGH_RTT_MS, evidence.relayConnectMs / RELAY_CONNECT_ROUND_TRIPS), "relay-connect");
  }
  const slow = rttMs !== null && rttMs >= HIGH_RTT_MS;
  const tier = Math.min(TIMEOUT_LADDER_MS.length - 1, evidence.step + (slow ? 1 : 0));
  const ladderMs = TIMEOUT_LADDER_MS[tier];
  return {
    timeoutMs: slow ? roundTripBudgetMs(rttMs, ladderMs, measuredBasis(basis) ? MAX_DIAL_TIMEOUT_MS : MAX_UNMEASURED_TIMEOUT_MS) : ladderMs,
    basis: slow ? basis : "default",
    rttMs
  };
}
function measuredBasis(basis) {
  return basis === "relay-rtt" || basis === "peer-rtt";
}
function roundTripBudgetMs(rttMs, minimumMs, maximumMs) {
  return Math.min(maximumMs, Math.max(minimumMs, Math.round(rttMs * HANDSHAKE_ROUND_TRIPS)));
}
function relayProbeTimeoutMs(minimumMs, relayRttMs, relayConnectMs) {
  const rttMs = relayRttMs ?? (relayConnectMs === null ? null : relayConnectMs / RELAY_CONNECT_ROUND_TRIPS);
  return rttMs === null ? minimumMs : roundTripBudgetMs(rttMs, minimumMs, MAX_PROBE_TIMEOUT_MS);
}
function peerRecoveryWindowMs(dialTimeoutMs2) {
  return dialTimeoutMs2 > LONGEST_LADDER_TIMEOUT_MS ? RECOVERY_WINDOW_MS + 2 * dialTimeoutMs2 : RECOVERY_WINDOW_MS;
}

// ../../packages/agent-net/src/session/binarySegments.ts
var BINARY_MIN_CHARS = 16 * 1024;
var MAX_BINARY_SEGMENTS = 4096;
var MARK = "\0b";
var SEGMENT = MARK + "#";
var ESCAPED = MARK + "=";
var ALPHABET2 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
var INDEX = new Int16Array(128).fill(-1);
for (let index = 0; index < ALPHABET2.length; index++) INDEX[ALPHABET2.charCodeAt(index)] = index;
function isStrictBase64Chars(text2) {
  const padding = text2.endsWith("==") ? 2 : text2.endsWith("=") ? 1 : 0;
  const end = text2.length - padding;
  for (let index = 0; index < end; index++) {
    const code = text2.charCodeAt(index);
    if (code >= 128 || INDEX[code] < 0) return false;
  }
  return true;
}
function base64Codec(platform) {
  const { Buffer: NodeBuffer, atob: atobFn, btoa: btoaFn } = platform;
  const canonicalBase64Bytes2 = (text2) => {
    if (text2.length % 4 !== 0) return null;
    if (NodeBuffer && text2.length >= BINARY_MIN_CHARS && text2.length <= 512 * 1024) {
      const bytes = NodeBuffer.from(text2, "base64");
      if (bytes.toString("base64") !== text2) return null;
      return new Uint8Array(bytes.buffer, bytes.byteOffset, bytes.byteLength);
    }
    if (!isStrictBase64Chars(text2)) return null;
    const padding = text2.endsWith("==") ? 2 : text2.endsWith("=") ? 1 : 0;
    if (padding) {
      const last = INDEX[text2.charCodeAt(text2.length - padding - 1)];
      if ((last & (padding === 2 ? 15 : 3)) !== 0) return null;
    }
    if (NodeBuffer) {
      const bytes = NodeBuffer.from(text2, "base64");
      return new Uint8Array(bytes.buffer, bytes.byteOffset, bytes.byteLength);
    }
    const length = text2.length / 4 * 3 - padding, out = new Uint8Array(length);
    if (atobFn) {
      const binary = atobFn(text2);
      for (let index = 0; index < length; index++) out[index] = binary.charCodeAt(index);
      return out;
    }
    for (let at2 = 0, offset = 0; at2 < text2.length; at2 += 4) {
      const value = INDEX[text2.charCodeAt(at2)] << 18 | INDEX[text2.charCodeAt(at2 + 1)] << 12 | (INDEX[text2.charCodeAt(at2 + 2)] & 63) << 6 | INDEX[text2.charCodeAt(at2 + 3)] & 63;
      out[offset++] = value >> 16;
      if (offset < length) out[offset++] = value >> 8 & 255;
      if (offset < length) out[offset++] = value & 255;
    }
    return out;
  };
  const base64Of2 = (bytes) => {
    if (NodeBuffer) return NodeBuffer.from(bytes.buffer, bytes.byteOffset, bytes.byteLength).toString("base64");
    if (btoaFn) {
      const parts2 = [];
      for (let at2 = 0; at2 < bytes.length; at2 += 8192) parts2.push(String.fromCharCode.apply(null, bytes.subarray(at2, at2 + 8192)));
      return btoaFn(parts2.join(""));
    }
    const parts = [], codes2 = [];
    for (let at2 = 0; at2 < bytes.length; at2 += 3) {
      const a2 = bytes[at2], b = bytes[at2 + 1], c = bytes[at2 + 2];
      codes2.push(
        ALPHABET2.charCodeAt(a2 >> 2),
        ALPHABET2.charCodeAt((a2 & 3) << 4 | (b ?? 0) >> 4),
        b === void 0 ? 61 : ALPHABET2.charCodeAt((b & 15) << 2 | (c ?? 0) >> 6),
        c === void 0 ? 61 : ALPHABET2.charCodeAt(c & 63)
      );
      if (codes2.length >= 8192) {
        parts.push(String.fromCharCode(...codes2));
        codes2.length = 0;
      }
    }
    if (codes2.length) parts.push(String.fromCharCode(...codes2));
    return parts.join("");
  };
  return { canonicalBase64Bytes: canonicalBase64Bytes2, base64Of: base64Of2 };
}
var { canonicalBase64Bytes, base64Of } = base64Codec(globalThis);
function hasBase64Run(text2) {
  for (let index = 0, run = 0; index < text2.length; index++) {
    const code = text2.charCodeAt(index);
    if (code < 128 && INDEX[code] >= 0) {
      if (++run >= BINARY_MIN_CHARS) return true;
    } else run = 0;
  }
  return false;
}
function extractSegments(message, json) {
  if (json.length < BINARY_MIN_CHARS || !hasBase64Run(json)) return { json, segments: [] };
  const segments = [];
  const out = JSON.stringify(message, (_key, value) => {
    if (typeof value !== "string") return value;
    if (value.length >= BINARY_MIN_CHARS && segments.length < MAX_BINARY_SEGMENTS) {
      const bytes = canonicalBase64Bytes(value);
      if (bytes) {
        segments.push(bytes);
        return SEGMENT + (segments.length - 1);
      }
    }
    return value.startsWith(MARK) ? ESCAPED + value : value;
  });
  return segments.length ? { json: out, segments } : { json, segments: [] };
}
function restoreSegments(json, segments) {
  return JSON.parse(json, (_key, value) => {
    if (typeof value !== "string" || !value.startsWith(MARK)) return value;
    if (value.startsWith(ESCAPED)) return value.slice(ESCAPED.length);
    const index = value.startsWith(SEGMENT) ? Number(value.slice(SEGMENT.length)) : NaN;
    if (!Number.isInteger(index) || index < 0 || index >= segments.length || String(index) !== value.slice(SEGMENT.length)) {
      throw new Error("AGENT_NET_SESSION_FRAME_INVALID");
    }
    return base64Of(segments[index]);
  });
}

// ../../packages/agent-net/src/session/lanes.ts
var SESSION_LANES = ["control", "normal", "background"];
var MAX_SESSION_MESSAGE_BYTES = 16 * 1024 * 1024;
var BULK_REQUEST_BYTES = 256 * 1024;
var MAX_SESSION_HELD_BYTES = 64 * 1024 * 1024;
var BODY_STREAM_BYTES = 64 * 1024;
var INLINE_RESULT_PREFIX_BYTES = 4 + 64;
var MAX_ABANDONABLE_BODIES = 256;
var MAX_OPEN_BODIES = 1024;
var MAX_ABANDONED_KEYS = 1024;
var LANE_INDEX = { control: 0, normal: 1, background: 2 };
var encoder = new TextEncoder();
var decoder = new TextDecoder();
function isCount(value) {
  return typeof value === "number" && Number.isSafeInteger(value) && value >= 0;
}
function isFrame(value, lane) {
  if (!value || typeof value !== "object" || Array.isArray(value)) return false;
  const { m, c, p: p2, r, b, o, z: z2, i, x, y } = value;
  if (x !== void 0) return c === "control" && lane === "control" && m === void 0 && z2 === void 0 && isCount(x) && x > 0;
  return (c === "control" || c === "request" || c === "result" || c === "push") && (p2 === void 0 || Array.isArray(p2) && p2.length === SESSION_LANES.length && p2.every(isCount)) && (r === void 0 || isCount(r)) && (b === void 0 || isCount(b)) && (o === void 0 || o === 1 && c === "request" && lane === "background") && (z2 === void 0 || m === void 0 && Array.isArray(z2) && z2.length === 2 && z2.every(isCount) && z2[1] <= MAX_SESSION_MESSAGE_BYTES) && (i === void 0 || z2 !== void 0 && c === "result" && typeof i === "string" && i.length <= 256) && (y === void 0 || z2 !== void 0 && Array.isArray(y) && y.length >= 2 && y.length <= MAX_BINARY_SEGMENTS + 1 && y.every(isCount) && y.reduce((total, part) => total + part, 0) === z2[1]);
}
var SessionLanes = class {
  constructor(options) {
    __publicField(this, "options", options);
    __publicField(this, "sentPushes", [0, 0, 0]);
    __publicField(this, "sentNormalRequests", 0);
    __publicField(this, "deliveredPushes", [0, 0, 0]);
    __publicField(this, "deliveredNormalRequests", 0);
    __publicField(this, "sentMovedRequests", 0);
    __publicField(this, "deliveredMovedRequests", 0);
    __publicField(this, "inbound", SESSION_LANES.map(() => ({ chunks: [], length: 0, queue: [], busy: false })));
    __publicField(this, "heldBytes", 0);
    __publicField(this, "closed", false);
    __publicField(this, "nextBodyKey", 1 + Math.floor(Math.random() * 1073741823));
    __publicField(this, "outgoingBodies", /* @__PURE__ */ new Map());
    __publicField(this, "inboundBodies", /* @__PURE__ */ new Map());
    __publicField(this, "abandonedKeys", /* @__PURE__ */ new Set());
    __publicField(this, "pumping", false);
    __publicField(this, "pumpAgain", false);
  }
  send(lane, kind, message, options = {}) {
    if (this.closed) throw new Error("AGENT_NET_SESSION_CLOSED");
    const frame = { m: message, c: kind };
    if (kind === "result" || options.afterEarlier) frame.p = [...this.sentPushes];
    if (kind === "request" && lane === "control" || options.afterEarlier) frame.r = this.sentNormalRequests;
    const ordered = kind === "request" && lane !== "background" && !options.unordered || options.afterEarlier;
    if (ordered && this.sentMovedRequests > 0) frame.b = this.sentMovedRequests;
    const json = JSON.stringify(message);
    const jsonBytes = json === void 0 ? 0 : byteLength(json);
    const encodeStamps = () => json === void 0 ? JSON.stringify(frame) : JSON.stringify({ ...frame, m: void 0 });
    let stampsJson = encodeStamps();
    let bodyBytes = json === void 0 ? byteLength(stampsJson) : 5 + jsonBytes + byteLength(stampsJson);
    let moved = false;
    if (kind === "request" && lane !== "background" && bodyBytes > BULK_REQUEST_BYTES) {
      lane = "background";
      moved = true;
      frame.r = this.sentNormalRequests;
      delete frame.b;
      if (!options.unordered) frame.o = 1;
      stampsJson = encodeStamps();
      bodyBytes = json === void 0 ? byteLength(stampsJson) : 5 + jsonBytes + byteLength(stampsJson);
    }
    const index = LANE_INDEX[lane];
    if (bodyBytes > MAX_SESSION_MESSAGE_BYTES) throw new Error("PAYLOAD_TOO_LARGE");
    if (bodyBytes >= BODY_STREAM_BYTES && json !== void 0 && this.options.openBody) {
      const key2 = this.nextBodyKey;
      const writer = this.options.openBody(lane, key2);
      if (writer) {
        this.nextBodyKey = this.nextBodyKey >= 2147483647 ? 1 : this.nextBodyKey + 1;
        const { json: text2, segments } = extractSegments(message, json);
        const content = encoder.encode(text2);
        const total = segments.reduce((sum, segment) => sum + segment.length, content.length);
        const { m: _message, ...stamps } = frame;
        const stub = {
          ...stamps,
          z: [key2, total],
          ...kind === "result" && options.id ? { i: options.id } : {},
          ...segments.length ? { y: [content.length, ...segments.map((segment) => segment.length)] } : {}
        };
        this.writeFrame(lane, encoder.encode(JSON.stringify(stub)));
        writer.write(content);
        for (const segment of segments) writer.write(segment);
        writer.finish();
        if (kind === "result" && options.id) {
          if (this.outgoingBodies.size >= MAX_ABANDONABLE_BODIES) this.outgoingBodies.delete(this.outgoingBodies.keys().next().value);
          this.outgoingBodies.set(options.id, { writer, key: key2 });
        }
        this.counted(kind, lane, index, moved, options);
        return lane;
      }
    }
    this.writeInlineFrame(lane, json, stampsJson, jsonBytes, bodyBytes);
    this.counted(kind, lane, index, moved, options);
    return lane;
  }
  writeInlineFrame(lane, json, stampsJson, jsonBytes, bodyBytes) {
    const bytes = new Uint8Array(4 + bodyBytes);
    new DataView(bytes.buffer).setUint32(0, bodyBytes, false);
    if (typeof encoder.encodeInto === "function") {
      if (json === void 0) {
        encoder.encodeInto(stampsJson, bytes.subarray(4));
      } else {
        bytes[4] = 123;
        bytes[5] = 34;
        bytes[6] = 109;
        bytes[7] = 34;
        bytes[8] = 58;
        encoder.encodeInto(json, bytes.subarray(9, 9 + jsonBytes));
        bytes[9 + jsonBytes] = 44;
        encoder.encodeInto(stampsJson.slice(1), bytes.subarray(10 + jsonBytes));
      }
    } else {
      const encoded = encoder.encode(json === void 0 ? stampsJson : `{"m":${json},${stampsJson.slice(1)}`);
      bytes.set(encoded, 4);
    }
    this.options.write(lane, bytes);
  }
  writeFrame(lane, body) {
    const bytes = new Uint8Array(4 + body.length);
    new DataView(bytes.buffer).setUint32(0, body.length, false);
    bytes.set(body, 4);
    this.options.write(lane, bytes);
  }
  counted(kind, lane, index, moved, options) {
    if (kind === "push") this.sentPushes[index]++;
    if (kind === "request" && lane === "normal") this.sentNormalRequests++;
    if (moved && !options.unordered) this.sentMovedRequests++;
  }
  abandonResult(id) {
    const body = this.outgoingBodies.get(id);
    if (!body) return false;
    this.outgoingBodies.delete(id);
    body.writer.abandon();
    if (!this.closed) this.writeFrame("control", encoder.encode(JSON.stringify({ c: "control", x: body.key })));
    return true;
  }
  receiveBody(key2, bytes) {
    if (this.closed || this.abandonedKeys.has(key2)) return;
    let body = this.inboundBodies.get(key2);
    if (!body) {
      if (bytes === null) return;
      if (this.inboundBodies.size >= MAX_OPEN_BODIES) {
        this.fail(new Error("AGENT_NET_SESSION_BACKLOG"));
        return;
      }
      body = { chunks: [], length: 0, ended: false };
      this.inboundBodies.set(key2, body);
    }
    if (bytes === null) {
      body.ended = true;
      this.pump();
      return;
    }
    if (body.ended) {
      this.fail(new Error("AGENT_NET_SESSION_FRAME_INVALID"));
      return;
    }
    if (!bytes.length) return;
    const retained = bytes.buffer.byteLength > bytes.byteLength * 2 ? bytes.slice() : bytes;
    body.chunks.push(retained);
    body.length += retained.length;
    this.heldBytes += retained.length;
    if (body.length > (body.total ?? MAX_SESSION_MESSAGE_BYTES)) {
      this.fail(new Error("AGENT_NET_SESSION_FRAME_TOO_LARGE"));
      return;
    }
    if (this.heldBytes > MAX_SESSION_HELD_BYTES) {
      this.fail(new Error("AGENT_NET_SESSION_BACKLOG"));
      return;
    }
    if (body.id !== void 0) this.options.onProgress?.(body.id, body.length, body.total);
    if (body.length === body.total) this.pump();
  }
  receive(lane, bytes) {
    if (this.closed) return;
    const state = this.inbound[LANE_INDEX[lane]];
    if (bytes.length) {
      state.chunks.push(bytes);
      state.length += bytes.length;
    }
    while (state.length >= 4) {
      const head = peek(state, 4);
      const length = new DataView(head.buffer, head.byteOffset, 4).getUint32(0, false);
      if (length > MAX_SESSION_MESSAGE_BYTES) {
        this.fail(new Error("AGENT_NET_SESSION_FRAME_TOO_LARGE"));
        return;
      }
      if (state.length < 4 + length) {
        if (this.options.onInlineResult && state.length >= INLINE_RESULT_PREFIX_BYTES && state.length - bytes.length < INLINE_RESULT_PREFIX_BYTES) {
          const prefix3 = decoder.decode(peek(state, INLINE_RESULT_PREFIX_BYTES).subarray(4));
          const id = /^\{"m":\{"t":"result","id":"([^"\\]+)",/.exec(prefix3)?.[1];
          state.inlineResultId = id;
        }
        if (state.inlineResultId && bytes.length) this.options.onInlineResult?.(state.inlineResultId, false);
        break;
      }
      state.inlineResultId = void 0;
      const body = take(state, 4 + length).subarray(4);
      let frame;
      try {
        frame = JSON.parse(decoder.decode(body));
      } catch {
        this.fail(new Error("AGENT_NET_SESSION_FRAME_INVALID"));
        return;
      }
      if (!isFrame(frame, lane)) {
        this.fail(new Error("AGENT_NET_SESSION_FRAME_INVALID"));
        return;
      }
      if (frame.x !== void 0) {
        this.bodyAbandoned(frame.x);
        continue;
      }
      if (frame.z && !this.expectBody(frame)) return;
      if (frame.c === "result" && !frame.z) {
        const message = frame.m;
        if (message?.t === "result" && typeof message.id === "string") this.options.onInlineResult?.(message.id, true);
      }
      state.queue.push({ frame, bytes: length });
      this.heldBytes += length;
    }
    if (this.heldBytes + state.length > MAX_SESSION_HELD_BYTES) {
      this.fail(new Error("AGENT_NET_SESSION_BACKLOG"));
      return;
    }
    const chunkCount = state.chunks.length;
    if (chunkCount > 0) {
      const head = state.chunks[0];
      if (head.buffer.byteLength > head.byteLength * 2) state.chunks[0] = head.slice();
      if (chunkCount > 1) {
        const tail = state.chunks[chunkCount - 1];
        if (tail.buffer.byteLength > tail.byteLength * 2) state.chunks[chunkCount - 1] = tail.slice();
      }
    }
    this.pump();
  }
  close() {
    this.closed = true;
    for (const state of this.inbound) {
      state.queue.length = 0;
      state.chunks = [];
      state.length = 0;
    }
    this.inboundBodies.clear();
    this.outgoingBodies.clear();
    this.abandonedKeys.clear();
    this.heldBytes = 0;
  }
  bodyAbandoned(key2) {
    if (this.abandonedKeys.size >= MAX_ABANDONED_KEYS) this.abandonedKeys.delete(this.abandonedKeys.values().next().value);
    this.abandonedKeys.add(key2);
    const body = this.inboundBodies.get(key2);
    if (!body) return;
    this.heldBytes -= body.length;
    body.chunks = [];
    body.length = 0;
    body.ended = true;
  }
  expectBody(frame) {
    const [key2, total] = frame.z;
    let body = this.inboundBodies.get(key2);
    if (!body) {
      if (this.inboundBodies.size >= MAX_OPEN_BODIES) {
        this.fail(new Error("AGENT_NET_SESSION_BACKLOG"));
        return false;
      }
      body = { chunks: [], length: 0, ended: false };
      this.inboundBodies.set(key2, body);
    }
    if (body.total !== void 0 || body.length > total) {
      this.fail(new Error("AGENT_NET_SESSION_FRAME_INVALID"));
      return false;
    }
    body.total = total;
    if (this.abandonedKeys.has(key2)) {
      body.ended = true;
      return true;
    }
    body.id = frame.i;
    if (body.id !== void 0 && body.length > 0) this.options.onProgress?.(body.id, body.length, total);
    return true;
  }
  ready(lane, frame) {
    if (frame.z) {
      const body = this.inboundBodies.get(frame.z[0]);
      if (!body || !body.ended && body.length < frame.z[1]) return false;
    }
    if (frame.p && frame.p.some((count, index) => this.deliveredPushes[index] < count)) return false;
    if (frame.r !== void 0 && this.deliveredNormalRequests < frame.r) return false;
    if (frame.b !== void 0 && this.deliveredMovedRequests < frame.b) return false;
    return true;
  }
  pump() {
    if (this.pumping) {
      this.pumpAgain = true;
      return;
    }
    this.pumping = true;
    try {
      do {
        this.pumpAgain = false;
        for (let lane = 0; lane < this.inbound.length && !this.closed; lane++) {
          const state = this.inbound[lane];
          while (!state.busy && !this.closed) {
            let pick = -1;
            for (let index = 0; index < state.queue.length; index++) {
              const entry = state.queue[index];
              if (index > 0 && entry.frame.c !== "result") break;
              if (this.ready(lane, entry.frame)) {
                pick = index;
                break;
              }
              if (entry.frame.c !== "result" || !entry.frame.z) break;
            }
            if (pick < 0) break;
            const head = pick === 0 ? state.queue.shift() : state.queue.splice(pick, 1)[0];
            this.heldBytes -= head.bytes;
            let message = head.frame.m;
            if (head.frame.z) {
              const [key2, total] = head.frame.z;
              const body = this.inboundBodies.get(key2);
              this.inboundBodies.delete(key2);
              this.heldBytes -= body.length;
              if (body.length < total) {
                this.delivered(lane, head.frame);
                this.pumpAgain = true;
                continue;
              }
              try {
                const bytes = join(body.chunks, body.length), y = head.frame.y;
                if (!y) message = JSON.parse(decoder.decode(bytes));
                else {
                  const segments = [];
                  for (let index = 1, offset = y[0]; index < y.length; offset += y[index], index++) segments.push(bytes.subarray(offset, offset + y[index]));
                  message = restoreSegments(decoder.decode(bytes.subarray(0, y[0])), segments);
                }
              } catch {
                this.fail(new Error("AGENT_NET_SESSION_FRAME_INVALID"));
                return;
              }
            }
            state.busy = true;
            let result = void 0;
            try {
              result = this.options.deliver(message, SESSION_LANES[lane]);
            } catch {
              result = void 0;
            }
            if (result && typeof result.then === "function") {
              const settle = () => {
                this.delivered(lane, head.frame);
                this.pump();
              };
              result.then(settle, settle);
            } else {
              this.delivered(lane, head.frame);
              this.pumpAgain = true;
            }
          }
        }
      } while (this.pumpAgain && !this.closed);
    } finally {
      this.pumping = false;
    }
  }
  delivered(lane, frame) {
    this.inbound[lane].busy = false;
    if (frame.c === "push") this.deliveredPushes[lane]++;
    if (frame.c === "request" && lane === LANE_INDEX.normal) this.deliveredNormalRequests++;
    if (frame.c === "request" && frame.o === 1) this.deliveredMovedRequests++;
  }
  fail(error) {
    if (this.closed) return;
    this.close();
    this.options.onError(error);
  }
};
function join(chunks, length) {
  if (chunks.length === 1) return chunks[0];
  const out = new Uint8Array(length);
  let offset = 0;
  for (const chunk of chunks) {
    out.set(chunk, offset);
    offset += chunk.length;
  }
  return out;
}
function peek(state, count) {
  const first = state.chunks[0];
  if (first.length >= count) return first.subarray(0, count);
  const out = new Uint8Array(count);
  let filled = 0;
  for (const chunk of state.chunks) {
    const part = chunk.subarray(0, count - filled);
    out.set(part, filled);
    filled += part.length;
    if (filled === count) break;
  }
  return out;
}
function take(state, count) {
  state.length -= count;
  const first = state.chunks[0];
  if (first.length >= count) {
    if (first.length === count) state.chunks.shift();
    else state.chunks[0] = first.subarray(count);
    return first.subarray(0, count);
  }
  const out = new Uint8Array(count);
  let filled = 0, used = 0;
  while (filled < count) {
    const chunk = state.chunks[used];
    const part = chunk.subarray(0, count - filled);
    out.set(part, filled);
    filled += part.length;
    if (part.length === chunk.length) used++;
    else state.chunks[used] = chunk.subarray(part.length);
  }
  state.chunks.splice(0, used);
  return out;
}

// ../../packages/agent-net/src/session/peer.ts
var SENDS = {
  call: /* @__PURE__ */ new Set(["open", "invoke", "cancel", "close"]),
  serve: /* @__PURE__ */ new Set(["accept", "reject", "result", "push", "close"])
};
var RECEIVES = { call: SENDS.serve, serve: SENDS.call };
var RESULT_STALL_MS = 15e3;
var EXPIRED_BEFORE_DELIVERY = "request expired before delivery";
var MAX_CANCELLED_REQUESTS = 1024;
var MAX_RESULT_CLOCK_ANCHOR_RTT_MS = 2e3;
var nextId = 0;
var newId = () => `s${Date.now().toString(36)}-${(++nextId).toString(36)}`;
var SessionPeer = class {
  constructor(options) {
    __publicField(this, "options", options);
    __publicField(this, "lanes");
    __publicField(this, "pending", /* @__PURE__ */ new Map());
    __publicField(this, "opening", /* @__PURE__ */ new Map());
    __publicField(this, "inboundLane", /* @__PURE__ */ new Map());
    __publicField(this, "broken", null);
    __publicField(this, "cancelled", /* @__PURE__ */ new Set());
    __publicField(this, "receivedAt", 0);
    __publicField(this, "cancelledInFlight", /* @__PURE__ */ new Set());
    __publicField(this, "lagFloor", null);
    __publicField(this, "peerClockLowerBound");
    __publicField(this, "canStartRequest");
    this.canStartRequest = options.canStartRequest;
    const openBody = options.bodies ? options.wire.openBody?.bind(options.wire) : void 0;
    this.lanes = new SessionLanes({
      write: (lane, bytes) => options.wire.write(lane, bytes),
      deliver: (message, lane) => this.deliver(message, lane),
      onError: (error) => this.dispose(error.message),
      ...openBody ? { openBody } : {},
      onProgress: (id, received, total) => this.progress(id, received >= total),
      onInlineResult: (id, complete) => {
        this.resultStarted(id);
        this.reportResultProgress(id, complete);
      }
    });
    options.wire.onData((lane, bytes) => {
      this.receivedAt = performance.now();
      this.lanes.receive(lane, bytes);
    });
    options.wire.onBody?.((key2, bytes) => {
      this.receivedAt = performance.now();
      this.lanes.receiveBody(key2, bytes);
    });
    options.wire.onDrain?.(() => options.onDrain?.());
  }
  get bufferedAmount() {
    return this.options.wire.bufferedAmount;
  }
  get closedReason() {
    return this.broken;
  }
  open(payload, timeoutMs, onSettled) {
    const fail = (error) => {
      onSettled?.({ error });
      return Promise.reject(error);
    };
    if (this.broken) return fail(new SessionError(this.broken, "session closed"));
    if (!this.maySend("open")) return fail(forbidden("open"));
    const id = newId();
    return new Promise((resolve, reject) => {
      const accepted = (opened) => {
        onSettled?.({ opened });
        resolve(opened);
      };
      const refused = (error) => {
        onSettled?.({ error });
        reject(error);
      };
      const sentAt = performance.now();
      const timer = setTimeout(() => {
        this.opening.delete(id);
        refused(new SessionError("LINK_TIMEOUT", "no answer to session open"));
      }, timeoutMs);
      this.opening.set(id, { resolve: accepted, reject: refused, timer, sentAt });
      try {
        this.send("control", "control", { t: "open", id, payload });
      } catch (error) {
        if (!this.opening.delete(id)) return;
        clearTimeout(timer);
        refused(error instanceof Error ? error : new Error(String(error)));
      }
    });
  }
  accept(id, payload) {
    this.send("control", "control", { t: "accept", id, payload, at: performance.now() });
  }
  reject(id, code, message) {
    this.send("control", "control", { t: "reject", id, code, message });
  }
  close(reason) {
    if (!this.broken) this.send("control", "control", { t: "close", reason }, { afterEarlier: true });
  }
  presence(payload) {
    if (!this.broken) this.send("control", "control", { t: "presence", payload });
  }
  request(channel, args, options = {}) {
    const settled = (result) => {
      options.onSettled?.(result);
      return Promise.resolve(result);
    };
    if (this.broken) return settled(failure(this.broken, "session closed"));
    if (!this.maySend("invoke")) return settled(failure("FORBIDDEN", forbidden("invoke").message));
    const id = options.id ?? newId();
    if (this.pending.has(id)) return settled(failure("NOT_SENT", "request id already in flight on this session"));
    const lane = options.lane ?? this.options.laneFor(channel, options.background);
    return new Promise((done) => {
      const now2 = performance.now();
      const resolve = (result) => {
        options.onSettled?.(result);
        done(result);
      };
      const entry = {
        resolve,
        timer: null,
        written: false,
        sentAt: now2,
        onResultStarted: options.onResultStarted,
        onResultProgress: options.onResultProgress
      };
      const timeoutMs = options.timeoutMs;
      if (timeoutMs !== void 0) {
        entry.timer = setTimeout(() => this.expire(id, entry, `no result within ${timeoutMs}ms`), timeoutMs);
      }
      this.pending.set(id, entry);
      try {
        const deadline = timeoutMs !== void 0 && this.peerClockLowerBound !== void 0 ? now2 + timeoutMs + this.peerClockLowerBound : void 0;
        this.send(
          lane,
          "request",
          {
            t: "invoke",
            id,
            channel,
            args,
            ...options.extra ? { x: options.extra } : {},
            at: Math.round(now2),
            ...timeoutMs !== void 0 ? { ms: timeoutMs } : {},
            ...deadline !== void 0 ? { deadline } : {}
          },
          { unordered: options.unordered }
        );
        entry.written = true;
      } catch (error) {
        this.settle(id, failure(error instanceof Error && error.message === "PAYLOAD_TOO_LARGE" ? "PAYLOAD_TOO_LARGE" : "NOT_SENT", String(error)));
      }
    });
  }
  respond(id, result) {
    if (this.cancelledInFlight.delete(id)) {
      this.inboundLane.delete(id);
      return;
    }
    const lane = this.inboundLane.get(id) ?? "normal";
    this.send(lane, "result", { t: "result", id, result, at: performance.now() }, { id });
    this.inboundLane.delete(id);
  }
  cancelRequest(id) {
    const entry = this.pending.get(id);
    if (entry) this.expire(id, entry, "request was cancelled");
  }
  expire(id, entry, message) {
    if (this.pending.get(id) !== entry) return;
    this.pending.delete(id);
    if (entry.timer) clearTimeout(entry.timer);
    if (entry.written && !this.broken) {
      try {
        this.send("control", "control", { t: "cancel", id });
      } catch {
      }
    }
    entry.resolve(failure("INVOKE_TIMEOUT", message));
  }
  resultStarted(id, entry = this.pending.get(id)) {
    if (!entry?.onResultStarted) return;
    const notify = entry.onResultStarted;
    entry.onResultStarted = void 0;
    queueMicrotask(() => {
      if (this.pending.get(id) === entry) notify();
    });
  }
  reportResultProgress(id, complete, entry = this.pending.get(id)) {
    if (!entry?.onResultProgress) return;
    const now2 = performance.now();
    if (!complete && entry.progressNotifiedAt !== void 0 && now2 - entry.progressNotifiedAt < 500) return;
    entry.progressNotifiedAt = now2;
    const notify = entry.onResultProgress;
    if (complete) entry.onResultProgress = void 0;
    queueMicrotask(() => {
      if (this.pending.get(id) === entry) notify(complete);
    });
  }
  progress(id, complete) {
    const entry = this.pending.get(id);
    if (!entry) return;
    const first = entry.progressAt === void 0;
    entry.progressAt = performance.now();
    entry.complete || (entry.complete = complete);
    this.reportResultProgress(id, complete, entry);
    if (!first) return;
    this.resultStarted(id, entry);
    if (!entry.timer) return;
    clearTimeout(entry.timer);
    const check2 = () => {
      const idle = performance.now() - (entry.complete ? Math.max(entry.progressAt, this.receivedAt) : entry.progressAt);
      if (idle >= RESULT_STALL_MS) this.expire(id, entry, `result stalled for ${RESULT_STALL_MS}ms`);
      else entry.timer = setTimeout(check2, RESULT_STALL_MS - idle);
    };
    entry.timer = setTimeout(check2, RESULT_STALL_MS);
  }
  push(channel, payload) {
    this.send("normal", "push", { t: "push", channel, payload });
  }
  dispose(code) {
    if (this.broken) return;
    this.broken = code;
    this.lanes.close();
    const writtenCode = code === "SESSION_REPLACED" ? "SESSION_REPLACED" : "DEVICE_OFFLINE";
    for (const [id, entry] of this.pending) {
      if (entry.timer) clearTimeout(entry.timer);
      this.pending.delete(id);
      entry.resolve(failure(entry.written ? writtenCode : "NOT_SENT", `session ${code}`));
    }
    for (const [id, open] of this.opening) {
      clearTimeout(open.timer);
      this.opening.delete(id);
      open.reject(new SessionError(writtenCode, `session ${code}`));
    }
    this.inboundLane.clear();
    this.cancelledInFlight.clear();
    this.options.onBroken?.(code);
  }
  send(lane, kind, message, options) {
    if (this.broken) throw new SessionError(this.broken, "session closed");
    if (!this.maySend(message.t)) throw forbidden(message.t);
    return this.lanes.send(lane, kind, message, options);
  }
  maySend(type) {
    const role = this.options.role ?? "both";
    return role === "both" || SENDS[role].has(type);
  }
  observePeerClock(source, peerAt, recvMono, sentMono) {
    if (typeof peerAt !== "number" || !Number.isFinite(peerAt)) return;
    const sampleLower = peerAt - recvMono;
    const sampleUpper = sentMono !== void 0 ? peerAt - sentMono : void 0;
    const tightSample = sentMono !== void 0 && recvMono - sentMono <= MAX_RESULT_CLOCK_ANCHOR_RTT_MS;
    if (this.peerClockLowerBound !== void 0 && sampleUpper !== void 0 && this.peerClockLowerBound > sampleUpper) {
      this.peerClockLowerBound = sampleLower;
      return;
    }
    if (this.peerClockLowerBound === void 0) {
      if (source === "accept" || tightSample) this.peerClockLowerBound = sampleLower;
      return;
    }
    if (sampleLower > this.peerClockLowerBound) {
      this.peerClockLowerBound = sampleLower;
    }
  }
  isExpired(message) {
    if (typeof message.deadline === "number" && Number.isFinite(message.deadline)) {
      return performance.now() >= message.deadline;
    }
    const arrivedLag = lag(message);
    if (arrivedLag === null) return false;
    this.lagFloor = this.lagFloor === null ? arrivedLag : Math.min(this.lagFloor, arrivedLag);
    return typeof message.ms === "number" && arrivedLag - this.lagFloor >= message.ms;
  }
  settle(id, result) {
    const entry = this.pending.get(id);
    if (!entry) return;
    this.pending.delete(id);
    if (entry.timer) clearTimeout(entry.timer);
    entry.resolve(result);
  }
  deliver(message, arrivedOn) {
    const role = this.options.role ?? "both";
    if (role !== "both" && !RECEIVES[role].has(message?.t)) return;
    switch (message?.t) {
      case "invoke": {
        if (typeof message.id !== "string" || typeof message.channel !== "string" || !Array.isArray(message.args)) return;
        if (this.cancelled.delete(message.id)) return;
        if (this.isExpired(message)) {
          if (this.maySend("result") && !this.broken) {
            try {
              this.send(arrivedOn, "result", {
                t: "result",
                id: message.id,
                result: failure("INVOKE_TIMEOUT", EXPIRED_BEFORE_DELIVERY),
                at: performance.now()
              });
            } catch {
            }
          }
          return;
        }
        const onRequest = this.options.onRequest;
        if (!onRequest) return;
        this.inboundLane.set(message.id, arrivedOn);
        const extra = message.x && typeof message.x === "object" && !Array.isArray(message.x) ? message.x : void 0;
        try {
          const pending = onRequest({ id: message.id, channel: message.channel, args: message.args, lane: arrivedOn, ...extra ? { extra } : {} });
          if (pending && typeof pending.then === "function") {
            return Promise.resolve(pending).catch((error) => {
              this.inboundLane.delete(message.id);
              this.cancelledInFlight.delete(message.id);
              throw error;
            });
          }
          return pending;
        } catch (error) {
          this.inboundLane.delete(message.id);
          this.cancelledInFlight.delete(message.id);
          throw error;
        }
      }
      case "result": {
        const entry = this.pending.get(message.id);
        this.observePeerClock("result", message.at, performance.now(), entry?.sentAt);
        this.settle(message.id, message.result);
        return;
      }
      case "push":
        return this.options.onPush?.(message.channel, message.payload);
      case "open":
        return this.options.onOpen?.(message.id, message.payload);
      case "accept":
      case "reject": {
        const open = this.opening.get(message.id);
        if (!open) return;
        this.opening.delete(message.id);
        clearTimeout(open.timer);
        if (message.t === "accept") {
          this.observePeerClock("accept", message.at, performance.now(), open.sentAt);
          open.resolve(message.payload);
        } else open.reject(new SessionError(message.code, message.message));
        return;
      }
      case "cancel": {
        if (typeof message.id !== "string") return;
        if (this.lanes.abandonResult(message.id)) return;
        if (this.inboundLane.has(message.id)) {
          if (this.options.bodies) {
            if (this.cancelledInFlight.size >= MAX_CANCELLED_REQUESTS) this.cancelledInFlight.delete(this.cancelledInFlight.values().next().value);
            this.cancelledInFlight.add(message.id);
          }
          return;
        }
        if (this.cancelled.size >= MAX_CANCELLED_REQUESTS) this.cancelled.delete(this.cancelled.values().next().value);
        this.cancelled.add(message.id);
        return;
      }
      case "close":
        return this.options.onClose?.(message.reason);
      case "presence":
        return this.options.onPresence?.(message.payload);
    }
  }
};
function lag(message) {
  return typeof message.at === "number" && Number.isFinite(message.at) ? performance.now() - message.at : null;
}
var SessionError = class extends Error {
  constructor(code, message) {
    super(message);
    __publicField(this, "code", code);
  }
};
var failure = (code, message) => ({ ok: false, error: { code, message } });
var forbidden = (type) => new SessionError("FORBIDDEN", `this side of a one-way session does not send ${type}`);

// ../../packages/agent-net/src/portableSocket.ts
var REDIAL_TAKEOVER_MS = 1e4;
var REDIAL_FIRST_MS = 1e3;
var REDIAL_MAX_MS = 3e4;
var RELAY_STABLE_MS = 1e4;
var RELAY_SWITCH_SPACING_MS = 1e3;
var RELAY_SWITCH_RETRY_MS = 1e3;
var RELAY_SWITCH_GRACE_MS = 1e3;
var MAX_WRITTEN_REQUESTS = 1e4;
var RESTART_JITTER_MS = 250;
var LATE_DIAL_MS = 1e3;
var EARLY_DATAGRAMS = 32;
var EXECUTOR_TRANSIT_MS = 1500;
var REMEMBERED_CANDIDATE_DIAL_MS = 350;
var INITIAL_ONLINE_DIAL_RETRY_FAILURES = 2;
var SLOW_DIAL_MS = 5e3;
var SESSION_PRESENCE_FEATURE = "presence-v1";
var PRESENCE_DECLARATION_WAIT_MS = 1500;
var NOTIFY_QUEUE_LIMIT = 32;
function peerRuleOf(rule) {
  const ids = (list) => new Set(list.filter((id) => typeof id === "string"));
  return { allowed: Array.isArray(rule.allowed) ? ids(rule.allowed) : null, refused: Array.isArray(rule.refused) ? ids(rule.refused) : /* @__PURE__ */ new Set() };
}
function dialFailureReason(error) {
  const code = error?.code;
  if (typeof code === "string" && /^[A-Z][A-Z0-9_]{2,80}$/.test(code)) return code;
  const message = error instanceof Error ? error.message : "";
  if (/^[A-Z][A-Z0-9_]{2,80}$/.test(message)) return message;
  if (message === "handshake timed out") return "HANDSHAKE_TIMEOUT";
  if (message === "connection closed") return "CONNECTION_CLOSED";
  return "DIAL_FAILED";
}
function unrefTimer(timer) {
  if (typeof timer !== "number") timer.unref?.();
}
var Frames = class {
  constructor() {
    __publicField(this, "chunks", []);
    __publicField(this, "bytes", 0);
    __publicField(this, "expected", null);
  }
  push(input, consume) {
    this.chunks.push(input.slice());
    this.bytes += input.length;
    for (; ; ) {
      if (this.expected === null) {
        if (this.bytes < 4) return;
        const header = this.take(4);
        this.expected = new DataView(header.buffer, header.byteOffset, 4).getUint32(0, false);
        if (this.expected < 1 || this.expected > MAX_FRAME_BYTES) throw new Error("INVALID_FRAME_LENGTH");
      }
      if (this.bytes < this.expected) return;
      const value = JSON.parse(decodeUtf8(this.take(this.expected)));
      this.expected = null;
      if (!value || typeof value !== "object" || value.v !== PROTOCOL_VERSION || typeof value.kind !== "string") throw new Error("INVALID_FRAME");
      consume(value);
    }
  }
  take(size) {
    this.bytes -= size;
    const first = this.chunks[0];
    if (first.length >= size) {
      if (first.length === size) this.chunks.shift();
      else this.chunks[0] = first.subarray(size);
      return first.subarray(0, size);
    }
    const merged = concatBytes(this.chunks);
    this.chunks = merged.length === size ? [] : [merged.subarray(size)];
    return merged.subarray(0, size);
  }
};
function isWsWireGuardAuthorized(guard) {
  if (guard.isAuthorized && !guard.isAuthorized()) return false;
  if (guard.epochs) {
    for (const check2 of guard.epochs) {
      if (Atomics.load(new Int32Array(check2.buffer), 0) !== check2.expected) return false;
    }
  }
  return true;
}
function createChannelSendGuard(guard, replacement) {
  const epochViews = guard.epochs?.map((check2) => ({ view: new Int32Array(check2.buffer), expected: check2.expected }));
  const syncCheck = guard.isAuthorized;
  return {
    isAuthorized() {
      if (syncCheck && !syncCheck()) return false;
      if (epochViews) {
        for (const check2 of epochViews) {
          if (Atomics.load(check2.view, 0) !== check2.expected) return false;
        }
      }
      return true;
    },
    replacement,
    wireGuard: guard
  };
}
var AgentNetSocket = class extends SocketEvents {
  constructor(options) {
    super();
    __publicField(this, "options", options);
    __publicField(this, "transport");
    __publicField(this, "uplink", null);
    __publicField(this, "receiveDatagram", null);
    __publicField(this, "early", []);
    __publicField(this, "roster", /* @__PURE__ */ new Map());
    __publicField(this, "peerRule", { allowed: null, refused: /* @__PURE__ */ new Set() });
    __publicField(this, "delegations", /* @__PURE__ */ new Map());
    __publicField(this, "ownDelegation", null);
    __publicField(this, "knownV2", /* @__PURE__ */ new Set());
    __publicField(this, "peers", /* @__PURE__ */ new Map());
    __publicField(this, "drainingChannels", /* @__PURE__ */ new Map());
    __publicField(this, "openTimer");
    __publicField(this, "dialing", /* @__PURE__ */ new Map());
    __publicField(this, "redials", /* @__PURE__ */ new Map());
    __publicField(this, "redialSteps", /* @__PURE__ */ new Map());
    __publicField(this, "pendingRedialAttempts", /* @__PURE__ */ new Map());
    __publicField(this, "pendingRecoveryPeers", /* @__PURE__ */ new Set());
    __publicField(this, "initialDialFailures", /* @__PURE__ */ new Map());
    __publicField(this, "pendingInitialRetryPeers", /* @__PURE__ */ new Set());
    __publicField(this, "announcedPresence", /* @__PURE__ */ new Map());
    __publicField(this, "dialFailures", /* @__PURE__ */ new Map());
    __publicField(this, "longDials", /* @__PURE__ */ new Map());
    __publicField(this, "slowDials", /* @__PURE__ */ new Set());
    __publicField(this, "lastRelayConnectMs", null);
    __publicField(this, "pending", /* @__PURE__ */ new Map());
    __publicField(this, "pendingBytes", 0);
    __publicField(this, "writtenRequests", /* @__PURE__ */ new Set());
    __publicField(this, "sentRequests", /* @__PURE__ */ new Map());
    __publicField(this, "controllerRedial");
    __publicField(this, "lastControllerProbe", -Infinity);
    __publicField(this, "openCheck");
    __publicField(this, "lastLinkOpens", /* @__PURE__ */ new Map());
    __publicField(this, "connections", 0);
    __publicField(this, "closed", false);
    __publicField(this, "recoveryCheck");
    __publicField(this, "hadConnectedPeer", false);
    __publicField(this, "ready", false);
    __publicField(this, "arriving", true);
    __publicField(this, "localHello", null);
    __publicField(this, "reconnect", null);
    __publicField(this, "generation", 0);
    __publicField(this, "retryMs", 500);
    __publicField(this, "relayConnectAttempts", 0);
    __publicField(this, "duplicateIdentityCooldown", false);
    __publicField(this, "replacementStreak", 0);
    __publicField(this, "replacedReconnectUntil", 0);
    __publicField(this, "rosterValidUntil", 0);
    __publicField(this, "lan", null);
    __publicField(this, "lanCandidates", /* @__PURE__ */ new Map());
    __publicField(this, "rememberedCandidates", /* @__PURE__ */ new Set());
    __publicField(this, "peerPathPreferences", /* @__PURE__ */ new Map());
    __publicField(this, "openingRelay", null);
    __publicField(this, "connectingRelay", null);
    __publicField(this, "uplinkOptions", {
      instance: toBase64Url(Uint8Array.from({ length: 16 }, () => Math.floor(Math.random() * 256)))
    });
    __publicField(this, "switching", null);
    __publicField(this, "switchTimer");
    __publicField(this, "retiredUplinks", /* @__PURE__ */ new Map());
    __publicField(this, "directoryRevision", 0);
    __publicField(this, "executorExpiry");
    __publicField(this, "directoryRefresh");
    __publicField(this, "refreshingDirectory", false);
    __publicField(this, "notificationAbort", new AbortController());
    __publicField(this, "notifying", false);
    __publicField(this, "notifyQueue", []);
    __publicField(this, "drainArmed", false);
    __publicField(this, "sessionConfig", null);
    __publicField(this, "sessions", /* @__PURE__ */ new Map());
    __publicField(this, "sessionKeys", /* @__PURE__ */ new Map());
    __publicField(this, "verified", /* @__PURE__ */ new WeakMap());
    __publicField(this, "keyIndex", null);
    __publicField(this, "resendWhenRelayBack", false);
    __publicField(this, "lastAckCapabilitiesKey", null);
  }
  static async openWithBindings(options) {
    const socket = new this(options);
    socket.rosterValidUntil = options.directoryExpiresAt ?? 0;
    if (options.peerRule) socket.peerRule = peerRuleOf(options.peerRule);
    if (options.initialPeerPathPreferences) {
      for (const [id, pref] of Object.entries(options.initialPeerPathPreferences)) {
        if (pref === "direct" || pref === "relay") socket.peerPathPreferences.set(id, pref);
      }
    }
    socket.updateDirectory((options.cachedDirectory ?? []).map((view) => ({ ...view, online: false })), false);
    for (const [id, address] of options.initialCandidates ?? []) {
      if (socket.authorized(id)) {
        socket.lanCandidates.set(id, address);
        socket.rememberedCandidates.add(id);
      }
    }
    let relayError;
    let relayDone = null;
    if (!options.deferRelay || socket.roster.size === 0) {
      try {
        await socket.connectRelay();
      } catch (error) {
        if (socket.closed || socket.roster.size === 0) {
          socket.close();
          throw error;
        }
        socket.scheduleReconnect();
      }
    } else {
      let finishOpeningRelay;
      socket.openingRelay = new Promise((resolve) => {
        finishOpeningRelay = resolve;
      });
      relayDone = socket.connectRelay().then(() => {
        socket.openingRelay = null;
        finishOpeningRelay();
      }, (error) => {
        relayError = error;
        socket.openingRelay = null;
        finishOpeningRelay();
        if (socket.ready && !socket.closed) {
          for (const [id, view] of socket.roster) {
            if (id !== socket.deviceId && !socket.peers.has(id) && !socket.dialing.has(id) && !socket.lanCandidates.has(id) && !(view.online && socket.memberAccepted(id))) {
              socket.presence(id, false);
            }
          }
        }
        if (!socket.closed && socket.roster.size > 0) socket.scheduleReconnect();
      });
    }
    try {
      socket.transport = await options.bindings.createTransport({
        relay: {
          deviceId: options.client.identity.deviceId,
          isAvailable: (id) => socket.uplink !== null && socket.listedOnline(id),
          uplink: {
            kind: "agent-net",
            send: (id, data) => {
              if (socket.canSendDatagram(id)) socket.uplink?.send(id, data);
            },
            onDatagram: (receive) => {
              socket.receiveDatagram = receive;
            },
            close: () => void 0
          },
          udpCredentials: () => socket.uplink?.udp ?? null,
          guest: options.client.delegation?.kind === "provider-share" ? { hostDeviceId: options.client.delegation.hostDeviceId, canSend: (id) => socket.canSendDatagram(id) } : void 0
        },
        admit: (key2) => socket.deviceForKey(key2) !== void 0,
        admissionVersion: () => socket.directoryRevision,
        relayIdOf: (key2) => socket.deviceForKey(key2),
        admittedPeers: () => socket.peerIds().filter((id) => socket.authorized(id)).map((id) => ({ id: socket.transportKeyHex(id), relayId: id })),
        onLocalPortChanged: (port, reason) => {
          const currentDial = socket.transport?.dial;
          if (currentDial?.udp) currentDial.udp = { ...currentDial.udp, port };
          socket.lan?.updatePort?.(port);
          options.onUdpRebound?.(reason);
        },
        onFatal: () => socket.close(1006),
        onIncoming: (channel) => socket.adopt(channel, false)
      });
      if (socket.closed) {
        await socket.transport.close();
        await relayDone;
        throw relayError ?? new Error("AGENT_NET_SOCKET_CLOSED");
      }
      socket.uplink?.onDatagram((id, data) => socket.receive(id, data));
      const early = socket.early ?? [];
      socket.early = null;
      for (const { id, data } of early) socket.receiveDatagram?.(id, data);
      const dial = socket.transport.dial;
      if (options.bindings.createDiscovery && options.lanDiscovery !== false && dial.udp && !options.client.delegation) {
        socket.lan = options.bindings.createDiscovery({
          networkId: options.client.certificate.networkId,
          port: dial.udp.port,
          peers: () => socket.discoveryPeers(),
          certificateFor: (id) => socket.authorized(id) ? socket.roster.get(id)?.certificate : void 0,
          onCandidate(id, address) {
            if (!socket.authorized(id)) return;
            socket.rememberedCandidates.delete(id);
            socket.lanCandidates.set(id, address);
            options.onDirectAddress?.(id, address);
            if (socket.ready && !socket.peers.has(id)) void socket.dial(id).catch(() => void 0);
          }
        });
        socket.lan.start();
      }
      if (relayDone) {
        for (const id of socket.lanCandidates.keys()) {
          if (!socket.peers.has(id)) void socket.dial(id).catch(() => {
            if (!socket.openingRelay && !socket.peers.has(id) && !socket.roster.get(id)?.online) socket.presence(id, false);
          });
        }
      }
      socket.directoryRefresh = setInterval(() => {
        void socket.refreshDirectory().catch(() => void 0);
      }, 6 * 60 * 6e4);
      unrefTimer(socket.directoryRefresh);
      socket.openTimer = setTimeout(() => {
        if (!socket.closed) socket.emit("open");
      }, 0);
      return socket;
    } catch (error) {
      socket.close();
      throw error;
    }
  }
  get bufferedAmount() {
    let bytes = this.pendingBytes;
    for (const peer of this.peers.values()) bytes += peer.channel.bufferedAmount ?? 0;
    return bytes;
  }
  onDrain(listener) {
    this.on("drain", listener);
  }
  useSessions(config) {
    this.sessionConfig = config;
    for (const [deviceId, peer] of this.peers) this.attachSession(deviceId, peer);
  }
  session(key2) {
    return this.sessions.get(key2)?.session ?? null;
  }
  sessionDevice(key2) {
    return this.sessions.get(key2)?.deviceId ?? null;
  }
  onSession(listener) {
    this.on("session", listener);
  }
  async connectSession(key2) {
    if (this.closed || !this.sessionConfig) return false;
    if (!this.options.client.delegation && this.roster.has(key2) && this.sessionScope(key2) && !this.peers.has(key2) && !this.dialing.has(key2) && !this.lanCandidates.has(key2)) {
      if (!this.uplink && this.reconnect) this.reconnectRelayNow(false);
      const pendingRelay = this.openingRelay ?? this.connectingRelay;
      if (pendingRelay && (!this.uplink || this.roster.get(key2).online !== true)) {
        await pendingRelay;
        if (this.closed || !this.sessionConfig) return false;
      }
    }
    const deviceId = this.sessions.get(key2)?.deviceId ?? (this.options.client.delegation ? this.scopedPeerTarget(key2)?.relayId : this.roster.has(key2) && this.sessionScope(key2) && (this.peers.has(key2) || this.dialing.has(key2) || this.lanCandidates.has(key2) || this.roster.get(key2).online === true) ? key2 : void 0);
    if (!deviceId) return false;
    if (!this.peers.has(deviceId)) {
      try {
        await this.dial(deviceId);
      } catch {
        return this.peers.has(deviceId);
      }
    }
    return this.peers.has(deviceId);
  }
  sessionScope(deviceId) {
    if (this.options.client.delegation) {
      const own = this.ownDelegation;
      const key2 = own?.scope && delegationEndpointCertificate(own, deviceId) ? delegatedPeerKey(own, "host", deviceId) : null;
      return key2 ? { key: key2, role: "call" } : null;
    }
    const delegation = this.delegations.get(deviceId);
    if (delegation) {
      const key2 = delegatedPeerKey(delegation, "guest", delegation.guestDeviceId);
      return key2 ? { key: key2, role: "serve" } : null;
    }
    if (deviceId.startsWith("guest:") || this.sessionConfig?.delegatedOnly) return null;
    return { key: deviceId, role: "both" };
  }
  attachSession(deviceId, peer) {
    const scope = this.sessionConfig ? this.sessionScope(deviceId) : null;
    if (!scope) return;
    peer.channel.declareSessions?.([...scope.role === "both" ? [SESSION_PRESENCE_FEATURE] : [], ...peer.channel.sessionBodies ? [AGENT_NET_SESSION_V2] : []]);
    peer.channel.onSessionCapable?.(() => {
      const config = this.sessionConfig, wire = peer.channel.sessionWire?.();
      if (!config || !wire || this.closed || this.peers.get(deviceId) !== peer || this.sessions.has(scope.key) || this.sessionScope(deviceId)?.key !== scope.key) return;
      const handlers = config.handlers(scope.key);
      let session;
      const current = () => this.authorized(deviceId) && this.peers.get(deviceId) === peer && this.sessionScope(deviceId)?.key === scope.key;
      const guard = (handler) => handler && ((...args) => {
        if (!current()) {
          session.dispose("UNAUTHORIZED");
          return;
        }
        return handler(...args);
      });
      const unauthorized = () => {
        queueMicrotask(() => session.dispose("UNAUTHORIZED"));
        return new Error("UNAUTHORIZED");
      };
      const checked = {
        write: (lane, bytes) => {
          if (!current()) throw unauthorized();
          wire.write(lane, bytes);
        },
        get bufferedAmount() {
          return wire.bufferedAmount;
        },
        onData: (handler) => wire.onData((lane, bytes) => {
          if (bytes.length) this.notePeerReceived(peer);
          handler(lane, bytes);
        }),
        ...wire.openBody ? {
          openBody: (lane, key2) => {
            if (!current()) throw unauthorized();
            const body = wire.openBody(lane, key2);
            return body && {
              write: (bytes) => {
                if (!current()) throw unauthorized();
                body.write(bytes);
              },
              finish: () => body.finish(),
              abandon: () => body.abandon()
            };
          }
        } : {},
        ...wire.onBody ? { onBody: (handler) => wire.onBody((key2, bytes) => {
          if (bytes?.length) this.notePeerReceived(peer);
          handler(key2, bytes);
        }) } : {},
        ...wire.onDrain ? { onDrain: (handler) => wire.onDrain(handler) } : {}
      };
      const bodies = !!wire.openBody && peer.channel.sessionBodies === true && peer.channel.sessionFeatures?.().includes(AGENT_NET_SESSION_V2) === true;
      session = new SessionPeer({
        wire: checked,
        role: scope.role,
        laneFor: config.laneFor,
        bodies,
        canStartRequest: () => !!this.uplink || scope.role !== "both" || !this.options.shouldProbeControllerOpen || peer.channel.path?.() !== "relay" || peer.channel.usesSharedRelay?.() !== true || this.transport?.relayRoute?.()?.via === "udp",
        onOpen: guard(handlers.onOpen),
        onClose: guard(handlers.onClose),
        onRequest: guard(handlers.onRequest),
        onPush: guard(handlers.onPush),
        onDrain: guard(handlers.onDrain),
        onPresence: scope.role === "both" ? guard((payload) => this.peerPresence(peer, payload)) : guard(handlers.onPresence),
        onBroken: (code) => {
          if (this.sessions.get(scope.key)?.session === session) this.sessions.delete(scope.key);
          if (this.sessionKeys.get(deviceId) === scope.key) this.sessionKeys.delete(deviceId);
          handlers.onBroken?.(code);
          if (code === "UNAUTHORIZED" || code.startsWith("AGENT_NET_SESSION_")) peer.channel.close();
        }
      });
      this.sessions.set(scope.key, { peer, session, deviceId });
      this.sessionKeys.set(deviceId, scope.key);
      this.emit("session", scope.key, session, deviceId);
      if (scope.role === "both" && peer.presenceWait) {
        clearTimeout(peer.presenceWait);
        peer.presenceWait = void 0;
        this.sendPresence(peer);
      }
    });
  }
  get deviceId() {
    return this.options.client.identity.deviceId;
  }
  async refreshDirectory() {
    const client = this.options.client, revision = this.directoryRevision, generation = this.generation;
    if (this.closed || !this.uplink || this.refreshingDirectory || !client.directorySnapshot && !client.directory) return;
    if (client.delegation && client.delegation.expiresAt <= Date.now()) {
      this.close(1006);
      return;
    }
    this.refreshingDirectory = true;
    try {
      const snapshot = client.directorySnapshot ? await client.directorySnapshot() : { devices: await client.directory() };
      this.options.assertCurrent?.();
      if (!this.closed && this.uplink && this.options.client === client && this.generation === generation && this.directoryRevision === revision) {
        this.updateDirectory(snapshot.devices, true, snapshot.delegations);
      }
    } finally {
      this.refreshingDirectory = false;
    }
  }
  async replaceClient(next) {
    const previous = this.options.client;
    if (this.closed || next.base !== previous.base || next.rootPublicKey !== previous.rootPublicKey || next.certificate.networkId !== previous.certificate.networkId || next.certificate.subject !== previous.certificate.subject || next.identity.deviceId !== previous.identity.deviceId || next.identity.signingKey !== previous.identity.signingKey || next.identity.transportKey !== previous.identity.transportKey) throw new Error("AGENT_NET_IDENTITY_CHANGED");
    this.options.client = next;
    this.closeRetiredUplinks();
    const old = this.uplink;
    this.uplink = null;
    this.lastRelayConnectMs = null;
    this.clearRecoveryCheck();
    old?.close();
    if (this.ready) this.acknowledgeHello(false);
    if (this.reconnect) {
      clearTimeout(this.reconnect);
      this.reconnect = null;
    }
    try {
      await this.connectRelay();
    } catch (error) {
      if (!this.closed) this.scheduleReconnect();
      throw error;
    }
    if (this.closed || this.options.client !== next) throw new Error("AGENT_NET_SOCKET_CLOSED");
  }
  supports(deviceId) {
    return this.authorized(deviceId) && (this.peers.has(deviceId) || this.roster.get(deviceId)?.online === true);
  }
  canConnectSession(deviceId) {
    return this.supports(deviceId) || this.authorized(deviceId) && (this.dialing.has(deviceId) || this.lanCandidates.has(deviceId) || (this.openingRelay !== null || this.connectingRelay !== null) && this.roster.has(deviceId));
  }
  knowsPeer(deviceId) {
    return this.knownV2.has(deviceId);
  }
  knownPeers() {
    return [...this.knownV2];
  }
  certificateFor(deviceId) {
    return this.roster.get(deviceId)?.certificate;
  }
  scopedPeerTarget(peer) {
    if (this.options.client.delegation) {
      const own = this.ownDelegation, target = own && delegatedPeerTarget(own, peer, "guest");
      return target && this.authorized(target.relayId) ? target : null;
    }
    for (const [id, delegation] of this.delegations) {
      const target = delegatedPeerTarget(delegation, peer, "host");
      if (target && this.authorized(id)) return target;
    }
    return null;
  }
  setControllerRedialHandler(prepare) {
    this.controllerRedial = prepare;
  }
  pathTo(deviceId) {
    return this.peers.get(this.sessionDevice(deviceId) ?? deviceId)?.channel.path?.() ?? null;
  }
  isDialing(deviceId) {
    return this.dialing.has(deviceId) && this.authorized(deviceId);
  }
  peerSnapshot(deviceId, mode) {
    const resolvedId = this.sessionDevice(deviceId) ?? deviceId;
    const channel = this.peers.get(resolvedId)?.channel, path = channel?.path?.();
    if (!channel || !path) return null;
    const metrics = channel.pathMetrics?.(mode);
    const rtt = channel.stats?.()?.srttUs;
    const rttMs = metrics?.webrtcRttMs !== void 0 ? metrics.webrtcRttMs : typeof rtt === "number" && rtt > 0 ? rtt / 1e3 : null;
    const usesSharedRelay = channel.usesSharedRelay?.() ?? path === "relay";
    return {
      path,
      rttMs,
      usesSharedRelay,
      ...metrics ? {
        directRttMs: metrics.directRttMs,
        relayRttMs: metrics.relayRttMs,
        pathPreference: this.peerPathPreferences.get(resolvedId) ?? metrics.preference,
        peerRelayVia: metrics.peerRelayVia ?? null,
        ...metrics.directTransport ? { directTransport: metrics.directTransport } : {}
      } : {}
    };
  }
  setPeerPathPreference(deviceId, preference) {
    const retryWebRtc = preference === "direct" && this.peerPathPreferences.get(deviceId) !== "direct";
    if (preference === "auto") this.peerPathPreferences.delete(deviceId);
    else this.peerPathPreferences.set(deviceId, preference);
    this.peers.get(deviceId)?.channel.setPathPreference?.(preference, retryWebRtc);
  }
  relayDialBudget(deviceId) {
    return relayDialBudget({
      step: this.redialSteps.get(deviceId) ?? 0,
      relayRttMs: this.transport?.relayUdpRttMs?.() ?? this.transport?.relayRoute?.()?.rttMs ?? this.uplink?.relayRttMs ?? null,
      peerRttMs: this.fastestRelayedPeerRttMs(),
      relayProbeAgeMs: this.uplink?.relayProbeAgeMs?.() ?? null,
      relayConnectMs: this.lastRelayConnectMs
    });
  }
  fastestRelayedPeerRttMs() {
    let fastest = null;
    for (const { channel } of this.peers.values()) {
      if (channel.path?.() !== "relay") continue;
      const srttUs = channel.stats?.()?.srttUs;
      const rttMs = channel.pathMetrics?.("passive")?.relayRttMs ?? (typeof srttUs === "number" && srttUs > 0 ? srttUs / 1e3 : null);
      if (rttMs !== null && (fastest === null || rttMs < fastest)) fastest = rttMs;
    }
    return fastest;
  }
  listedOnline(deviceId) {
    return this.roster.get(deviceId)?.online === true && this.authorized(deviceId);
  }
  offlineConfirmed(deviceId) {
    if (this.options.client.delegation?.kind === "provider-share" || this.delegations.has(deviceId) || deviceId.startsWith("guest:")) return true;
    return !this.authorized(deviceId) || this.uplink !== null && this.roster.get(deviceId)?.online !== true;
  }
  unavailableCode(deviceId) {
    return this.offlineConfirmed(deviceId) ? "DEVICE_OFFLINE" : PEER_UNREACHABLE;
  }
  isRetryingPeer(deviceId) {
    return !this.peers.has(deviceId) && (this.dialFailures.has(deviceId) || this.slowDials.has(deviceId)) && !this.offlineConfirmed(deviceId);
  }
  reportDial(deviceId, report) {
    if (report.outcome === "connected") this.dialFailures.delete(deviceId);
    else this.dialFailures.set(deviceId, (this.dialFailures.get(deviceId) ?? 0) + 1);
    this.options.onPeerDial?.(deviceId, {
      ...report,
      attempt: report.outcome === "connected" ? null : this.dialFailures.get(deviceId),
      listedOnline: this.roster.get(deviceId)?.online === true,
      relayConnected: this.uplink !== null
    });
  }
  async dial(deviceId) {
    if (this.closed || this.peers.has(deviceId)) return;
    const existing = this.dialing.get(deviceId);
    if (existing) return existing;
    const key2 = this.transportKey(deviceId);
    if (!key2 || !this.authorized(deviceId)) {
      if (this.pending.has(deviceId)) this.failPending(deviceId);
      throw new Error("UNAUTHORIZED_PEER");
    }
    const lan = this.lanCandidates.get(deviceId);
    const remembered = lan !== void 0 && this.rememberedCandidates.has(deviceId);
    const startedAt = performance.now();
    const budget = this.relayDialBudget(deviceId);
    const relayTimeout = budget.timeoutMs === DEFAULT_DIAL_TIMEOUT_MS ? {} : { timeoutMs: budget.timeoutMs };
    let route = lan ? "lan" : "relay";
    let lanTried = lan !== void 0;
    let lanTimeoutMs = remembered ? REMEMBERED_CANDIDATE_DIAL_MS : DEFAULT_DIAL_TIMEOUT_MS;
    const entry = { id: keyHex(key2), dial: {
      relayId: deviceId,
      ...lan ? { udp: lan, preferUdp: true, ...remembered ? { timeoutMs: REMEMBERED_CANDIDATE_DIAL_MS } : {} } : relayTimeout
    } };
    const report = (outcome, error) => this.reportDial(deviceId, {
      outcome,
      route,
      lanTried,
      elapsedMs: Math.max(0, Math.round(performance.now() - startedAt)),
      timeoutMs: route === "relay" ? budget.timeoutMs : lanTimeoutMs,
      timeoutBasis: route === "relay" ? budget.basis : "default",
      rttMs: budget.rttMs,
      reason: outcome === "connected" ? null : dialFailureReason(error)
    });
    const connect2 = async (attempt = entry, candidate = lan, retry = true) => {
      try {
        return await this.transport.connect(attempt);
      } catch (error) {
        const latest = this.lanCandidates.get(deviceId);
        if (latest && (latest.address !== candidate?.address || latest.port !== candidate?.port)) {
          if (retry && !this.peers.has(deviceId) && this.authorized(deviceId) && this.transportKeyHex(deviceId) === entry.id) {
            route = "lan";
            lanTried = true;
            lanTimeoutMs = DEFAULT_DIAL_TIMEOUT_MS;
            return connect2({ id: entry.id, dial: { relayId: deviceId, udp: latest, preferUdp: true } }, latest, false);
          }
        } else if (candidate) {
          this.lanCandidates.delete(deviceId);
          this.rememberedCandidates.delete(deviceId);
        }
        if (candidate && !this.uplink && this.openingRelay) await this.openingRelay;
        if (!candidate || !this.uplink || this.peers.has(deviceId) || !this.authorized(deviceId) || this.transportKeyHex(deviceId) !== entry.id) throw error;
        route = "relay";
        return this.transport.connect({ id: entry.id, dial: { relayId: deviceId, ...relayTimeout } });
      }
    };
    const uplink = this.uplink;
    const dialing = (budget.timeoutMs > LONGEST_LADDER_TIMEOUT_MS ? this.abandonable(deviceId, connect2()) : connect2()).then(
      (channel) => {
        this.adopt(channel, true);
        report("connected");
      },
      (error) => {
        if (!this.closed && uplink === this.uplink && this.roster.get(deviceId)?.online && !this.peers.has(deviceId)) {
          if (this.transport?.relayRoute?.()?.via === "udp") this.transport.relayStalled?.(deviceId);
          else uplink?.probeRelay?.();
        }
        throw error;
      }
    ).catch((error) => {
      if (!this.closed && this.peers.has(deviceId)) report("superseded", error);
      else if (!this.closed) {
        const listedOnline = this.listedOnline(deviceId);
        const initialFailures = this.initialDialFailures.get(deviceId);
        let retryInitialOnlineDial = false;
        if (initialFailures !== void 0 && !listedOnline) {
          this.initialDialFailures.delete(deviceId);
          this.pendingInitialRetryPeers.delete(deviceId);
          if (this.announcedPresence.get(deviceId) !== false) this.presence(deviceId, false);
        } else if (initialFailures !== void 0 && initialFailures < INITIAL_ONLINE_DIAL_RETRY_FAILURES) {
          const nextFailures = initialFailures + 1;
          this.initialDialFailures.set(deviceId, nextFailures);
          if (nextFailures < INITIAL_ONLINE_DIAL_RETRY_FAILURES) {
            retryInitialOnlineDial = true;
            this.scheduleRedial(deviceId);
          } else {
            this.pendingInitialRetryPeers.delete(deviceId);
            if (this.announcedPresence.get(deviceId) === true) this.presence(deviceId, false);
          }
        }
        report("failed", error);
        if (this.pending.has(deviceId)) {
          if (this.pendingRecoveryPeers.has(deviceId)) this.onPendingDialFailure(deviceId);
          else if (retryInitialOnlineDial) {
            this.pendingInitialRetryPeers.add(deviceId);
            this.scheduleRedial(deviceId);
          } else this.failPending(deviceId);
        }
      }
      throw error;
    });
    this.dialing.set(deviceId, dialing);
    const slow = setTimeout(() => {
      if (this.closed || this.peers.has(deviceId)) return;
      this.slowDials.add(deviceId);
      this.options.onPeerDialSlow?.(deviceId);
    }, SLOW_DIAL_MS);
    unrefTimer(slow);
    try {
      await dialing;
    } finally {
      clearTimeout(slow);
      this.slowDials.delete(deviceId);
      if (this.dialing.get(deviceId) === dialing) this.dialing.delete(deviceId);
    }
  }
  abandonable(deviceId, connecting) {
    return new Promise((resolve, reject) => {
      const abandon = () => {
        this.longDials.delete(deviceId);
        this.redialSteps.delete(deviceId);
        reject(new Error("RELAY_REPLACED"));
        void connecting.then((channel) => channel.close(), () => void 0);
      };
      this.longDials.set(deviceId, abandon);
      const settle = () => {
        if (this.longDials.get(deviceId) === abandon) this.longDials.delete(deviceId);
      };
      connecting.then((channel) => {
        settle();
        resolve(channel);
      }, (error) => {
        settle();
        reject(error);
      });
    });
  }
  abandonLongDials() {
    for (const abandon of [...this.longDials.values()]) abandon();
  }
  failPending(deviceId, code = this.unavailableCode(deviceId)) {
    this.pendingRedialAttempts.delete(deviceId);
    this.pendingRecoveryPeers.delete(deviceId);
    this.pendingInitialRetryPeers.delete(deviceId);
    const queue = this.pending.get(deviceId);
    if (!queue) return;
    this.pending.delete(deviceId);
    const neverWritten = this.neverWrittenFrames(queue);
    for (const item of queue) {
      this.pendingBytes -= item.bytes;
      if (!item.resend) this.reject(item.frame, code, neverWritten);
    }
  }
  onPendingDialFailure(deviceId) {
    if (this.closed || this.peers.has(deviceId)) return;
    if (!this.roster.get(deviceId)?.online || !this.authorized(deviceId)) {
      this.failPending(deviceId);
      return;
    }
    const attempts = (this.pendingRedialAttempts.get(deviceId) ?? 0) + 1;
    if (attempts < 3) {
      this.pendingRedialAttempts.set(deviceId, attempts);
      this.scheduleRedial(deviceId);
      return;
    }
    this.failPending(deviceId);
    this.scheduleRedial(deviceId);
  }
  scheduleRedial(deviceId) {
    if (this.closed || this.redials.has(deviceId) || this.isSelfPeer(deviceId)) return;
    if (!this.roster.get(deviceId)?.online || !this.authorized(deviceId)) return;
    const step = this.redialSteps.get(deviceId) ?? 0;
    this.redialSteps.set(deviceId, step + 1);
    const first = this.deviceId < deviceId ? REDIAL_FIRST_MS : LATE_DIAL_MS;
    const delay = Math.min(REDIAL_MAX_MS, first * 2 ** step) * (0.8 + Math.random() * 0.4);
    const timer = setTimeout(() => {
      this.redials.delete(deviceId);
      if (this.closed || this.peers.has(deviceId)) return;
      if (!this.roster.get(deviceId)?.online || !this.authorized(deviceId)) {
        this.failPending(deviceId);
        return;
      }
      void this.dial(deviceId).catch(() => {
        if (!this.redials.has(deviceId)) this.scheduleRedial(deviceId);
      });
    }, delay);
    timer.unref?.();
    this.redials.set(deviceId, timer);
  }
  isSelfPeer(deviceId) {
    if (deviceId !== this.deviceId) return false;
    const grant = this.ownDelegation;
    if (!this.options.client.delegation || !grant?.scope || !this.delegationValid(grant)) return true;
    const endpoint3 = delegationEndpointCertificate(grant, deviceId);
    const identity = this.options.client.identity;
    return !endpoint3 || endpoint3.signingKey === identity.signingKey || endpoint3.transportKey === identity.transportKey;
  }
  discoveryPeers() {
    const peers = /* @__PURE__ */ new Map();
    for (const [id, view] of this.roster) {
      if (!this.authorized(id)) continue;
      peers.set(id, this.peers.get(id)?.channel.path?.() === "direct" ? "direct" : view.online ? "online" : "offline");
    }
    return peers;
  }
  canSendDatagram(deviceId) {
    if (!this.authorized(deviceId)) return false;
    const grant = this.ownDelegation;
    if (!grant || deviceId === grant.hostDeviceId) return true;
    const now2 = Math.max(Date.now(), this.options.client.proofNow?.() ?? 0);
    return !!delegationEndpointCertificate(grant, deviceId, now2 + EXECUTOR_TRANSIT_MS);
  }
  scheduleExecutorExpiry() {
    clearTimeout(this.executorExpiry);
    const now2 = Date.now();
    let next = Infinity;
    for (const executor of this.ownDelegation?.executors ?? []) {
      if (executor.expiresAt > now2) next = Math.min(next, executor.expiresAt);
    }
    if (!Number.isFinite(next)) return;
    this.executorExpiry = setTimeout(() => {
      if (this.closed) return;
      this.directoryRevision++;
      this.transport?.admissionChanged?.();
      this.dropUnauthorizedPeers();
      this.scheduleExecutorExpiry();
    }, next - now2);
    unrefTimer(this.executorExpiry);
  }
  authorized(deviceId) {
    const delegate = this.delegations.get(deviceId);
    if (delegate) return !this.closed && Date.now() < this.rosterValidUntil && delegationVisibleTo(delegate, this.options.client.identity) && this.delegationValid(delegate);
    const own = this.ownDelegation, endpoint3 = own && delegationEndpointCertificate(own, deviceId);
    if (this.options.client.delegation && (!own?.scope || !endpoint3 || !this.delegationValid(own))) return false;
    const view = this.roster.get(deviceId), c = view?.certificate;
    return !this.closed && Date.now() < this.rosterValidUntil && !!c && !this.isSelfPeer(deviceId) && this.memberAccepted(deviceId) && this.verifiedWindow(
      c,
      () => this.options.bindings.verifyCertificate(this.options.client.rootPublicKey, c),
      () => ({ notBefore: c.issuedAt - 3e4, expiresAt: c.expiresAt })
    ) && (!endpoint3 || endpoint3.signingKey === c.signingKey && endpoint3.transportKey === c.transportKey) && c.networkId === this.options.client.certificate.networkId && c.subject === this.options.client.certificate.subject;
  }
  verifiedWindow(value, check2, window) {
    const cached = this.verified.get(value), now2 = Date.now();
    if (cached !== void 0 && now2 >= cached.notBefore && now2 < cached.expiresAt) return true;
    if (!check2()) {
      this.verified.delete(value);
      return false;
    }
    this.verified.set(value, window());
    return true;
  }
  delegationValid(d) {
    return this.verifiedWindow(
      d,
      () => !!this.options.bindings.verifyDelegation?.(this.options.client.rootPublicKey, d),
      () => ({
        notBefore: Math.max(d.issuedAt, d.issuerCertificate.issuedAt) - 3e4,
        expiresAt: Math.min(d.expiresAt, d.issuerCertificate.expiresAt)
      })
    );
  }
  keys() {
    const cached = this.keyIndex;
    if (cached && cached.roster === this.roster && cached.delegations === this.delegations.size) return cached;
    const byKey = /* @__PURE__ */ new Map(), byId = /* @__PURE__ */ new Map();
    for (const id of this.peerIds()) {
      const key2 = this.transportKey(id);
      if (!key2) continue;
      const hex = keyHex(key2);
      byId.set(id, hex);
      const ids = byKey.get(hex);
      if (ids) ids.push(id);
      else byKey.set(hex, [id]);
    }
    return this.keyIndex = { roster: this.roster, delegations: this.delegations.size, byKey, byId };
  }
  deviceForKey(hex) {
    for (const id of this.keys().byKey.get(hex) ?? []) if (this.authorized(id)) return id;
    return void 0;
  }
  transportKeyHex(id) {
    return this.keys().byId.get(id);
  }
  peerIds() {
    return [...this.roster.keys(), ...this.delegations.keys()];
  }
  transportKey(id) {
    return this.delegations.get(id)?.guestTransportKey ?? this.roster.get(id)?.certificate.transportKey;
  }
  updateDirectory(directory, live = true, grants) {
    this.directoryRevision++;
    if (live) this.rosterValidUntil = Date.now() + CERT_LIFETIME_MS;
    const next = /* @__PURE__ */ new Map();
    for (const view of directory) {
      if (!view || typeof view !== "object") continue;
      const c = view.certificate;
      if (!this.options.bindings.verifyCertificate(this.options.client.rootPublicKey, c, c?.issuedAt) || c.networkId !== this.options.client.certificate.networkId || c.subject !== this.options.client.certificate.subject) continue;
      next.set(c.deviceId, view);
      this.knownV2.add(c.deviceId);
    }
    const holders = /* @__PURE__ */ new Map(), ownKey = this.options.client.identity.transportKey;
    for (const view of next.values()) {
      const held = holders.get(view.certificate.transportKey);
      if (!held || this.supersedes(view.certificate, held.certificate)) holders.set(view.certificate.transportKey, view);
    }
    for (const [id, view] of [...next]) {
      const c = view.certificate;
      if (holders.get(c.transportKey) !== view || c.transportKey === ownKey && id !== this.deviceId) next.delete(id);
    }
    if (live && this.ready && this.options.shouldProbeControllerOpen) for (const [id, peer] of this.peers) {
      if (this.roster.get(id)?.online && next.get(id)?.online === false && peer.channel.path?.() === "relay" && (peer.lastControllerDataAt !== void 0 || this.options.shouldProbeControllerOpen(id))) peer.relayOffline = true;
    }
    this.roster = next;
    this.keyIndex = null;
    if (grants) {
      this.delegations.clear();
      if (this.options.client.delegation) this.ownDelegation = grants.find((d) => d.scope && delegationVisibleTo(d, this.options.client.identity, this.options.client.delegation) && this.delegationValid(d)) ?? null;
      if (this.options.scoped && !this.options.client.delegation) for (const d of grants) {
        if (d.scope && d.networkId === this.options.client.certificate.networkId && delegationVisibleTo(d, this.options.client.identity) && this.delegationValid(d)) this.delegations.set("guest:" + d.id, d);
      }
      const keys = /* @__PURE__ */ new Map();
      for (const id of this.peerIds()) {
        const k = this.transportKey(id);
        keys.set(k, [...keys.get(k) ?? [], id]);
      }
      for (const ids of keys.values()) if (ids.length > 1) for (const id of ids) this.delegations.delete(id);
      this.keyIndex = null;
      this.scheduleExecutorExpiry();
      this.options.onDelegations?.(this.options.client.delegation ? this.ownDelegation ? [this.ownDelegation] : [] : [...this.delegations.values()]);
    }
    for (const [id, peer] of this.peers) if (peer.info && next.has(id)) {
      const view = next.get(id);
      const nextApp = view.app ?? peer.info.app;
      const nextSelfName = view.selfName ?? peer.info.selfName;
      if (peer.info.app === nextApp && peer.info.deviceName === view.name && peer.info.selfName === nextSelfName) continue;
      peer.info = { ...peer.info, app: nextApp, deviceName: view.name, selfName: nextSelfName };
      if (this.ready) this.deliver({ v: PROTOCOL_VERSION, kind: "presence-changed", payload: peer.info });
    }
    this.transport?.admissionChanged?.();
    this.dropUnauthorizedPeers();
    for (const id of [...this.pending.keys()]) {
      if (!this.peers.has(id) && !this.dialing.has(id) && !this.lanCandidates.has(id) && !this.roster.get(id)?.online) {
        this.failPending(id);
      }
    }
    for (const id of [...this.dialFailures.keys()]) if (!this.listedOnline(id)) this.dialFailures.delete(id);
    for (const id of [...this.initialDialFailures.keys()]) {
      if (!this.dialing.has(id) && (!this.roster.get(id)?.online || !this.authorized(id))) {
        this.initialDialFailures.delete(id);
        this.pendingInitialRetryPeers.delete(id);
      }
    }
    if (live) this.options.onDirectory?.([...next.values()]);
    this.dialRoster();
    this.syncRecoveryCheck();
  }
  supersedes(a2, b) {
    if (a2.deviceId === this.deviceId || b.deviceId === this.deviceId) return a2.deviceId === this.deviceId;
    return a2.issuedAt !== b.issuedAt ? a2.issuedAt > b.issuedAt : a2.deviceId > b.deviceId;
  }
  dropUnauthorizedPeers() {
    for (const id of this.lanCandidates.keys()) if (!this.authorized(id)) {
      this.lanCandidates.delete(id);
      this.rememberedCandidates.delete(id);
    }
    for (const [id, peer] of this.peers) if (!this.authorized(id) || keyHex(this.transportKey(id)) !== peer.key) {
      this.peers.delete(id);
      peer.channel.close({ drain: false });
      this.presence(id, false);
    }
    for (const [id, queue] of [...this.pending]) if (!this.authorized(id)) {
      this.pending.delete(id);
      this.pendingRedialAttempts.delete(id);
      this.pendingRecoveryPeers.delete(id);
      this.pendingInitialRetryPeers.delete(id);
      const neverWritten = this.neverWrittenFrames(queue);
      for (const item of queue) {
        this.pendingBytes -= item.bytes;
        this.reject(item.frame, "DEVICE_OFFLINE", neverWritten);
      }
    }
    for (const id of [...this.initialDialFailures.keys()]) if (!this.authorized(id)) {
      this.initialDialFailures.delete(id);
      this.pendingInitialRetryPeers.delete(id);
    }
    this.lan?.syncPeers?.();
  }
  dialRoster() {
    if (!this.ready) return;
    for (const [id, view] of this.roster) if (!this.peers.has(id)) {
      if (!this.openingRelay && !this.dialing.has(id) && !this.lanCandidates.has(id) && !(view.online && this.memberAccepted(id))) {
        this.presence(id, false);
      }
      this.dialOnline(id, view);
    }
    this.arrived();
  }
  dialOnline(id, view) {
    if (!view.online || this.isSelfPeer(id) || !this.memberAccepted(id)) return;
    if (!this.peers.has(id) && !this.initialDialFailures.has(id)) {
      this.initialDialFailures.set(id, 0);
    }
    if (this.deviceId < id || this.arriving) void this.dial(id).catch(() => {
      this.scheduleRedial(id);
    });
    else this.scheduleRedial(id);
  }
  arrived() {
    if (this.uplink) this.arriving = false;
  }
  receive(id, data) {
    if (this.receiveDatagram) this.receiveDatagram(id, data);
    else if (this.early && this.early.length < EARLY_DATAGRAMS) this.early.push({ id, data });
  }
  memberAccepted(deviceId) {
    return !this.peerRule.refused.has(deviceId) && (this.peerRule.allowed === null || this.peerRule.allowed.has(deviceId));
  }
  hasRecoverableOnlinePeer() {
    for (const [id, view] of this.roster) {
      if (view.online && !this.isSelfPeer(id) && this.authorized(id)) return true;
    }
    return false;
  }
  clearRecoveryCheck() {
    if (!this.recoveryCheck) return;
    clearTimeout(this.recoveryCheck);
    this.recoveryCheck = void 0;
  }
  syncRecoveryCheck() {
    if (this.closed || !this.ready || !this.uplink || !this.hadConnectedPeer || this.peers.size > 0 || !this.hasRecoverableOnlinePeer()) {
      this.clearRecoveryCheck();
      return;
    }
    if (this.recoveryCheck) return;
    let waitedMs = 0;
    const arm = (delayMs) => {
      this.recoveryCheck = setTimeout(() => {
        this.recoveryCheck = void 0;
        if (this.closed || !this.ready || !this.uplink || !this.hadConnectedPeer || this.peers.size > 0 || !this.hasRecoverableOnlinePeer()) return;
        waitedMs += delayMs;
        const remainingMs = this.peerRecoveryWindowMs() - waitedMs;
        if (remainingMs > 0) arm(remainingMs);
        else this.close(1006);
      }, delayMs);
      unrefTimer(this.recoveryCheck);
    };
    arm(REDIAL_MAX_MS);
  }
  peerRecoveryWindowMs() {
    let longestDialMs = 0;
    for (const id of this.roster.keys()) {
      if (!this.isSelfPeer(id) && this.listedOnline(id)) longestDialMs = Math.max(longestDialMs, this.relayDialBudget(id).timeoutMs);
    }
    return peerRecoveryWindowMs(longestDialMs);
  }
  recoverPeerPaths() {
    if (!this.ready || !this.uplink || this.closed) return;
    for (const [id, timer] of this.redials) {
      if (this.peers.has(id) || this.dialing.has(id) || !this.roster.get(id)?.online || !this.authorized(id)) continue;
      clearTimeout(timer);
      this.redials.delete(id);
      this.redialSteps.delete(id);
      void this.dial(id).catch(() => this.scheduleRedial(id));
    }
    this.syncRecoveryCheck();
  }
  networkChanged(options) {
    if (this.closed) return;
    this.lan?.networkChanged?.();
    this.options.client.resetMediaRoutes?.();
    this.transport?.networkChanged?.(options);
    if (!this.uplink) this.reconnectRelayNow(false);
    else {
      this.uplink.probeRelay?.();
      this.recoverPeerPaths();
      void this.refreshDirectory().catch(() => void 0);
    }
  }
  refreshLocalCandidates() {
    if (!this.closed) this.transport?.refreshLocalCandidates?.();
  }
  setStunServers(servers) {
    if (this.closed) return;
    this.transport?.setStunServers?.(servers);
  }
  relayStalled(deviceId) {
    if (this.closed) return;
    let peerId;
    if (deviceId) {
      const resolvedId = this.sessionDevice(deviceId) ?? deviceId;
      const peer = this.peers.get(resolvedId);
      if (peer?.channel.usesSharedRelay?.() === false) return;
      peerId = resolvedId;
    }
    this.transport?.relayStalled?.(peerId);
    if (this.transport?.relayRoute?.()?.via !== "udp") this.uplink?.probeRelay?.();
  }
  directStalled(deviceId) {
    if (this.closed || !deviceId) return;
    const resolvedId = this.sessionDevice(deviceId) ?? deviceId;
    this.peers.get(resolvedId)?.channel.directStalled?.();
  }
  replaceRelayConnection(options) {
    if (this.closed) return;
    this.lan?.networkChanged?.();
    this.retryMs = 500;
    this.options.client.resetMediaRoutes?.();
    this.transport?.networkChanged?.(options);
    const old = this.uplink;
    if (old) {
      this.uplink = null;
      this.lastRelayConnectMs = null;
      this.clearRecoveryCheck();
      old.close();
      if (this.ready) this.acknowledgeHello(false);
    }
    this.reconnectRelayNow(!!old);
  }
  resetSessionsAfterSuspend(options) {
    if (this.closed) return;
    for (const [id, peer] of [...this.peers]) {
      const key2 = this.sessionKeys.get(id);
      const attached = key2 === void 0 ? void 0 : this.sessions.get(key2);
      if (attached?.peer === peer) attached.session.dispose("DEVICE_OFFLINE");
      this.peers.delete(id);
      this.redialSteps.delete(id);
      this.options.onPathChanged?.(id, null);
      peer.channel.close({ drain: false });
    }
    this.replaceRelayConnection(options ?? { resetWebRtcBackoff: false });
    this.dialRoster();
  }
  reconnectRelayNow(force) {
    this.resendWhenRelayBack = true;
    if (Date.now() < this.replacedReconnectUntil) return;
    if (!force && !this.reconnect) return;
    if (this.reconnect) {
      clearTimeout(this.reconnect);
      this.reconnect = null;
    }
    const attempt = this.connectRelay(), generation = this.generation;
    void attempt.catch(() => {
      if (generation === this.generation && !this.uplink) this.scheduleReconnect();
    });
  }
  restartRelay() {
    if (this.closed) return;
    const old = this.uplink;
    if (old) {
      this.uplink = null;
      this.lastRelayConnectMs = null;
      this.clearRecoveryCheck();
      old.close();
      if (this.ready) this.acknowledgeHello(false);
    }
    if (this.reconnect) {
      clearTimeout(this.reconnect);
      this.reconnect = null;
    }
    this.generation++;
    this.resendWhenRelayBack = true;
    this.scheduleReconnect();
  }
  relayRoute() {
    return this.closed ? null : this.transport?.relayRoute?.() ?? null;
  }
  relayConnected() {
    return !this.closed && this.uplink !== null;
  }
  setDuplicateIdentityCooldown(active) {
    this.duplicateIdentityCooldown = active;
    if (!active) {
      this.replacementStreak = 0;
      this.replacedReconnectUntil = 0;
    }
  }
  whenInitialRelaySettled() {
    return this.openingRelay ?? Promise.resolve();
  }
  restrictPeers(rule) {
    const next = peerRuleOf(rule);
    const same = (a2, b) => a2 === b || !!a2 && !!b && a2.size === b.size && [...a2].every((id) => b.has(id));
    if (same(next.allowed, this.peerRule.allowed) && same(next.refused, this.peerRule.refused)) return;
    this.peerRule = next;
    this.directoryRevision++;
    this.transport?.admissionChanged?.();
    this.dropUnauthorizedPeers();
    this.dialRoster();
    this.syncRecoveryCheck();
  }
  sanitizeRelayError(error) {
    const code = error?.code;
    if (typeof code === "string" && /^[A-Z0-9_]{1,80}$/.test(code)) return code;
    const message = error instanceof Error ? error.message : "";
    if (/^[A-Z][A-Z0-9_]{2,80}$/.test(message)) return message;
    return "RELAY_CONNECT_FAILED";
  }
  connectUplink(client, options) {
    return client.connect(options);
  }
  observeShutdown(_transport, _dials) {
  }
  async connectRelay() {
    if (this.closed) return;
    const generation = ++this.generation;
    const attempt = ++this.relayConnectAttempts;
    let finishConnecting;
    const pending = new Promise((resolve) => {
      finishConnecting = resolve;
    });
    this.connectingRelay = pending;
    const connectStartedAt = performance.now();
    let uplink;
    try {
      const delegation = this.options.client.delegation;
      if (delegation && delegation.expiresAt <= Date.now()) {
        this.close(1006);
        throw new Error("AGENT_NET_DELEGATION_EXPIRED");
      }
      try {
        uplink = await this.connectUplink(this.options.client, this.uplinkOptions);
      } catch (error) {
        if (this.closed || generation !== this.generation) return;
        const message = error instanceof Error ? error.message : "";
        const guestClosed = delegation ? /^AGENT_NET_CLOSED_(4401|4403|4408|4410)$/.exec(message) : null;
        if (/^AGENT_NET_UPGRADE_(401|403)$/.test(message) || guestClosed) {
          this.options.onRelayConnectFailed?.(message, attempt, 0);
          if (delegation) {
            const closedGrant = { id: delegation.id, expiresAt: delegation.expiresAt };
            const closeCode = guestClosed ? Number(guestClosed[1]) : message.endsWith("403") ? 4403 : 4401;
            this.options.onRelayClosed?.(closeCode, void 0, message, closedGrant);
            this.close(closeCode === 4410 ? 4410 : 1006);
            throw error;
          }
          if (this.options.verifyUpgradeRefusal) {
            const refusal = this.confirmRevocation();
            this.closeWithCode(refusal.then((code) => {
              if (code === "DEVICE_REVOKED") return this.identityRefusalCode("AGENT_NET_CLOSED_4410");
              return code === null ? 1006 : this.identityRefusalCode(message);
            }));
            const confirmedCode = await refusal;
            if (confirmedCode === "DEVICE_REVOKED") throw Object.assign(new Error("DEVICE_REVOKED"), { code: "DEVICE_REVOKED" });
            if (confirmedCode !== null) throw Object.assign(new Error(confirmedCode), { code: confirmedCode });
            throw new Error("AGENT_NET_UPGRADE_UNCONFIRMED", { cause: error });
          }
          this.closeOnIdentityRefusal(message);
        } else {
          const restarting = message === "AGENT_NET_CLOSED_1012";
          const nextRetryMs = this.roster.size > 0 || restarting && this.transport ? this.reconnectDelay(restarting) : 0;
          if (restarting && nextRetryMs) this.scheduleReconnect(nextRetryMs);
          this.options.onRelayConnectFailed?.(this.sanitizeRelayError(error), attempt, nextRetryMs);
        }
        throw error;
      }
      if (this.closed || generation !== this.generation) {
        uplink.close();
        return;
      }
      this.openingRelay = null;
      this.useUplink(uplink, delegation, connectStartedAt, attempt);
    } finally {
      if (this.connectingRelay === pending) this.connectingRelay = null;
      finishConnecting();
    }
  }
  useUplink(uplink, delegation, startedAt, reconnectAttempt) {
    this.uplink = uplink;
    if (delegation) uplink.setDatagramGuard?.((id) => this.uplink === uplink && this.canSendDatagram(id));
    this.clearRecoveryCheck();
    this.lastRelayConnectMs = Math.max(0, Math.round(performance.now() - startedAt));
    if (reconnectAttempt !== null) {
      this.abandonLongDials();
      this.initialDialFailures.clear();
      this.pendingInitialRetryPeers.clear();
    }
    this.relayConnectAttempts = 0;
    this.replacedReconnectUntil = 0;
    const connectedAt = Date.now();
    if (reconnectAttempt !== null) this.options.onRelayConnected?.(reconnectAttempt);
    if (this.resendWhenRelayBack) {
      this.resendWhenRelayBack = false;
      this.transport?.networkChanged?.({ resetWebRtcBackoff: false });
    }
    this.updateDirectory(uplink.devices, true, uplink.delegations ?? []);
    this.options.onDelegationRequests?.(uplink.delegationRequests ?? []);
    this.recoverPeerPaths();
    uplink.onDatagram((id, data) => {
      if (this.uplink === uplink || this.retiredUplinks.has(uplink)) this.receive(id, data);
    });
    uplink.on("directory", () => {
      if (this.closed || this.uplink !== uplink) return;
      this.updateDirectory(uplink.devices, true, uplink.delegations ?? []);
      this.options.onDelegationRequests?.(uplink.delegationRequests ?? []);
    });
    uplink.on("reconnect", () => this.switchUplinkAfter(uplink, connectedAt + RELAY_SWITCH_SPACING_MS - Date.now()));
    uplink.once("close", (code, serverReason, localReason) => {
      const refused = [4410, 4401, 4403].includes(code) || !!delegation && code === 4408;
      if (this.closed || this.uplink !== uplink && !(refused && this.retiredUplinks.has(uplink))) return;
      if (this.uplink === uplink) {
        this.uplink = null;
        this.lastRelayConnectMs = null;
        this.clearRecoveryCheck();
        if (Date.now() - connectedAt >= RELAY_STABLE_MS) this.retryMs = 500;
      }
      const closedGrant = delegation ? { id: delegation.id, expiresAt: delegation.expiresAt } : void 0;
      this.options.onRelayClosed?.(code, serverReason, localReason, closedGrant);
      if (delegation && (code === 4401 || code === 4403 || code === 4408)) {
        this.close(1006);
        return;
      }
      if ([4410, 4401, 4403].includes(code)) {
        this.closeOnIdentityRefusal("AGENT_NET_CLOSED_" + code);
        return;
      }
      const switching = this.switching?.from === uplink ? this.switching : null;
      if (switching) this.connectingRelay = switching.settled;
      if (code === 4409 && !switching) {
        this.options.onRelayReplaced?.();
        if (this.duplicateIdentityCooldown) {
          if (Date.now() - connectedAt >= 5 * 6e4) this.replacementStreak = 0;
          const floor = computeDuplicateIdentityCooldownMs({ streak: ++this.replacementStreak, baseMs: 5e3, maxMs: 6e4 });
          this.replacedReconnectUntil = Date.now() + Math.round(floor * (0.7 + Math.random() * 0.3));
        }
      }
      if (code === 1006 && !localReason) this.resendWhenRelayBack = true;
      if (this.ready) this.acknowledgeHello(false);
      if (!switching) this.scheduleReconnect(this.reconnectDelay(code === 1012));
    });
    if (this.localHello && !this.options.client.delegation) uplink.presence(this.localHello.remoteControlEnabled, this.localHello.capabilities ?? [], this.localHello);
    if (this.ready) this.acknowledgeHello(false);
    if (uplink.reconnectRequested) this.switchUplinkAfter(uplink, RELAY_SWITCH_SPACING_MS);
  }
  switchUplinkAfter(current, delayMs) {
    if (this.closed || this.uplink !== current || this.switching?.from === current) return;
    clearTimeout(this.switchTimer);
    this.switchTimer = setTimeout(() => {
      void this.switchUplink(current);
    }, Math.max(0, delayMs));
    unrefTimer(this.switchTimer);
  }
  async switchUplink(current) {
    if (this.closed || this.uplink !== current || this.switching?.from === current) return;
    const generation = ++this.generation, { delegation } = this.options.client, startedAt = performance.now();
    let settle;
    const switching = { from: current, settled: new Promise((resolve) => {
      settle = resolve;
    }) };
    this.switching = switching;
    try {
      let next = null;
      try {
        next = await this.connectUplink(this.options.client, this.uplinkOptions);
      } catch {
        next = null;
      }
      if (this.switching === switching) this.switching = null;
      if (this.closed || generation !== this.generation) {
        next?.close();
        return;
      }
      const uninterrupted = this.uplink === current;
      if (next) {
        if (uninterrupted) this.retireUplink(current);
        this.useUplink(next, delegation, startedAt, uninterrupted ? null : ++this.relayConnectAttempts);
      } else if (uninterrupted) this.switchUplinkAfter(current, RELAY_SWITCH_RETRY_MS);
      else this.scheduleReconnect(this.reconnectDelay(true));
    } finally {
      if (this.connectingRelay === switching.settled) this.connectingRelay = null;
      settle();
    }
  }
  retireUplink(uplink) {
    const timer = setTimeout(() => {
      this.retiredUplinks.delete(uplink);
      uplink.close();
    }, RELAY_SWITCH_GRACE_MS);
    unrefTimer(timer);
    this.retiredUplinks.set(uplink, timer);
  }
  closeRetiredUplinks() {
    const retired = [...this.retiredUplinks];
    this.retiredUplinks.clear();
    for (const [uplink, timer] of retired) {
      clearTimeout(timer);
      uplink.close();
    }
  }
  acknowledgeHello(force = true) {
    const capabilities = [
      ...this.uplink?.notifications && this.options.bindings.notify ? [SERVER_CAPABILITY_NOTIFY] : [],
      ...this.options.scoped || this.options.client.delegation?.scope ? [SHARED_TASK_RELAY_CAPABILITY, PROVIDER_SHARE_RELAY_CAPABILITY, DEVICE_SHARE_RELAY_CAPABILITY] : []
    ];
    const key2 = capabilities.join(",");
    if (!force && this.lastAckCapabilitiesKey === key2) return;
    this.lastAckCapabilitiesKey = key2;
    this.deliver({ v: PROTOCOL_VERSION, kind: "hello-ack", payload: {
      serverProtocolVersion: PROTOCOL_VERSION,
      deviceId: this.deviceId,
      userId: this.options.userId,
      capabilities
    } });
  }
  reconnectDelay(restarting = false) {
    const jitter = restarting ? Math.floor(Math.random() * (RESTART_JITTER_MS + 1)) : 0;
    return Math.max(this.retryMs - jitter, this.replacedReconnectUntil - Date.now());
  }
  scheduleReconnect(delay = this.reconnectDelay()) {
    if (this.closed || this.reconnect || this.uplink) return;
    this.reconnect = setTimeout(() => {
      this.reconnect = null;
      if (this.uplink) return;
      void this.connectRelay().catch(() => this.scheduleReconnect());
    }, delay);
    unrefTimer(this.reconnect);
    this.retryMs = Math.min(15e3, this.retryMs * 2);
  }
  send(text2, handoffOnClose = false) {
    this.sendFrame(text2, void 0, handoffOnClose);
  }
  sendGuarded(text2, wireGuard) {
    this.sendFrame(text2, wireGuard);
  }
  scrubUnauthorizedPending() {
    if (this.closed) return;
    for (const [id, queue] of [...this.pending]) {
      for (let i = 0; i < queue.length; ) {
        const item = queue[i];
        if (item.wireGuard && !isWsWireGuardAuthorized(item.wireGuard)) {
          this.pendingBytes -= item.bytes;
          if (item.wireGuard.replacement !== null) {
            try {
              const replacement = JSON.parse(item.wireGuard.replacement);
              const nextBytes = utf8(item.wireGuard.replacement).length;
              queue[i] = { frame: replacement, bytes: nextBytes, ...item.resend ? { resend: true } : {}, handoffOnClose: true };
              this.pendingBytes += nextBytes;
              i += 1;
              continue;
            } catch {
            }
          }
          queue.splice(i, 1);
          continue;
        }
        i += 1;
      }
      if (queue.length === 0) this.pending.delete(id);
    }
    for (const peer of this.peers.values()) peer.channel.scrubPendingGuarded?.();
    for (const [channel, timer] of this.drainingChannels) {
      channel.scrubPendingGuarded?.();
      if ((channel.bufferedAmount ?? 0) === 0) {
        clearTimeout(timer);
        this.drainingChannels.delete(channel);
      }
    }
  }
  sendFrame(text2, wireGuard, handoffOnClose = false) {
    if (this.closed) throw new Error("AGENT_NET_SOCKET_CLOSED");
    if (wireGuard && !isWsWireGuardAuthorized(wireGuard)) {
      if (wireGuard.replacement === null) return;
      text2 = wireGuard.replacement;
      wireGuard = void 0;
      handoffOnClose = true;
    }
    if (byteLength(text2) > MAX_FRAME_BYTES) throw new Error("PAYLOAD_TOO_LARGE");
    const frame = JSON.parse(text2);
    if (frame.v !== PROTOCOL_VERSION) throw new Error("VERSION_MISMATCH");
    if (!this.ready) {
      if (frame.kind !== "hello") return;
      this.localHello = frame.payload;
      this.ready = true;
      if (!this.options.client.delegation) this.uplink?.presence(this.localHello.remoteControlEnabled, this.localHello.capabilities ?? [], this.localHello);
      this.acknowledgeHello();
      for (const [id, view] of this.roster) if (!this.isSelfPeer(id)) {
        if (!this.openingRelay && !this.peers.has(id) && !this.dialing.has(id) && !this.lanCandidates.has(id) && !(view.online && this.memberAccepted(id))) {
          this.presence(id, false);
        }
        this.dialOnline(id, view);
      }
      this.arrived();
      for (const peer of this.peers.values()) {
        if (peer.info) this.deliver({ v: PROTOCOL_VERSION, kind: "presence-changed", payload: peer.info });
        this.sendPresence(peer);
      }
      for (const id of this.lanCandidates.keys()) if (!this.peers.has(id)) {
        void this.dial(id).catch(() => {
          if (!this.openingRelay && !this.peers.has(id) && !this.roster.get(id)?.online) this.presence(id, false);
        });
      }
      this.syncRecoveryCheck();
      return;
    }
    if (frame.kind === "ping") {
      this.deliver({ v: PROTOCOL_VERSION, kind: "pong" });
      return;
    }
    if (frame.kind === "presence-set") {
      this.localHello = { ...this.localHello, ...frame.payload };
      if (!this.options.client.delegation) this.uplink?.presence(this.localHello.remoteControlEnabled, this.localHello.capabilities ?? [], this.localHello);
      for (const peer of this.peers.values()) this.sendPresence(peer);
      return;
    }
    if (frame.kind === "notify") {
      if (this.notifyQueue.length >= NOTIFY_QUEUE_LIMIT) {
        this.reject(frame, "BACKPRESSURE");
        return;
      }
      this.notifyQueue.push(frame);
      if (!this.notifying) void this.drainNotifications();
      return;
    }
    if (!ROUTED_KINDS.has(frame.kind)) return;
    this.route(frame, wireGuard, handoffOnClose);
  }
  async drainNotifications() {
    this.notifying = true;
    try {
      while (!this.closed && this.notifyQueue.length > 0) await this.notify(this.notifyQueue.shift());
    } finally {
      this.notifying = false;
    }
  }
  async notify(frame) {
    if (!this.uplink?.notifications || !this.options.bindings.notify) return;
    try {
      const payload = frame.payload;
      if (!payload || !["session-done", "session-error", "session-needs-reply"].includes(payload.category) || typeof payload.title !== "string" || typeof payload.deepLink !== "string" || payload.deepLink.length > 512 || typeof payload.collapseId !== "string") throw new Error("INVALID_NOTIFICATION");
      const recipients = [...this.roster.values()].filter((v) => v.notificationKey && this.authorized(v.certificate.deviceId) && (!payload.targetDeviceId || v.certificate.deviceId === payload.targetDeviceId));
      let failed = false;
      for (const recipient of recipients.slice(0, 256)) {
        this.options.assertCurrent?.();
        if (this.closed || this.notificationAbort.signal.aborted) return;
        try {
          await this.options.bindings.notify(recipient, payload, this.notificationAbort.signal, this.options.client);
        } catch {
          failed = true;
        }
      }
      if (failed && !this.closed) this.reject(frame, "NOTIFICATION_DELIVERY_FAILED");
    } catch {
      if (!this.closed) this.reject(frame, "NOTIFICATION_DELIVERY_FAILED");
    }
  }
  route(frame, wireGuard, handoffOnClose = false) {
    if (wireGuard && !isWsWireGuardAuthorized(wireGuard)) {
      if (wireGuard.replacement === null) return;
      frame = JSON.parse(wireGuard.replacement);
      wireGuard = void 0;
      handoffOnClose = true;
    }
    const unscoped = !this.options.client.delegation && frame.sharedTask === void 0 && frame.providerShare === void 0 && frame.deviceShare === void 0;
    let id = frame.dst;
    const own = this.ownDelegation;
    if (this.options.client.delegation) {
      const projected = own && scopedFrame(own, frame, "guest", frame.dst);
      if (!projected) {
        this.reject(frame, "FORBIDDEN");
        return;
      }
      frame = projected;
      id = projected.dst;
    } else if (frame.sharedTask !== void 0 || frame.providerShare !== void 0 || frame.deviceShare !== void 0) {
      const match = [...this.delegations].find(([, d]) => this.authorized("guest:" + d.id) && frameMatchesDelegation(d, frame));
      const projected = match && scopedFrame(match[1], frame, "host", this.deviceId);
      if (!match || !projected) {
        this.reject(frame, "FORBIDDEN");
        return;
      }
      id = match[0];
      frame = projected;
    }
    if (!id || !this.authorized(id)) {
      this.reject(frame, "DEVICE_OFFLINE");
      return;
    }
    const resend = frame.kind === "link-open" && !!frame.id && this.sentRequests.has(frame.id);
    if (frame.id && ["invoke", "link-open"].includes(frame.kind)) {
      const now2 = performance.now();
      for (const [request, item] of this.sentRequests) {
        if (now2 - item.at <= 15 * 6e4) break;
        this.sentRequests.delete(request);
      }
      for (const [peer2, last] of this.lastLinkOpens) if (!this.sentRequests.has(last.id)) this.lastLinkOpens.delete(peer2);
      if (!resend) {
        const existed = this.sentRequests.delete(frame.id);
        if (!existed && this.sentRequests.size >= 1e4) {
          this.reject(frame, "BACKPRESSURE");
          return;
        }
        this.sentRequests.set(frame.id, {
          peer: id,
          at: now2,
          ...frame.dst !== void 0 ? { dst: frame.dst } : {},
          ...frame.sharedTask !== void 0 ? { sharedTask: frame.sharedTask } : {},
          ...frame.providerShare !== void 0 ? { providerShare: frame.providerShare } : {},
          ...frame.deviceShare !== void 0 ? { deviceShare: frame.deviceShare } : {}
        });
      }
      if (frame.kind === "link-open" && unscoped && this.lastLinkOpens.get(id)?.id !== frame.id) this.lastLinkOpens.set(id, { id: frame.id });
    }
    const peer = this.peers.get(id);
    if (peer) {
      this.write(peer, frame, resend, wireGuard, handoffOnClose);
      return;
    }
    const bytes = byteLength(JSON.stringify(frame));
    const queue = this.pending.get(id) ?? [];
    if (queue.length >= 64 || this.bufferedAmount + bytes > MAX_CHANNEL_PENDING_BYTES) {
      if (!resend) this.reject(frame, "BACKPRESSURE");
      return;
    }
    queue.push({ frame, bytes, resend, ...wireGuard ? { wireGuard } : {}, ...handoffOnClose ? { handoffOnClose: true } : {} });
    this.pending.set(id, queue);
    this.pendingBytes += bytes;
    if (this.dialing.has(id) || (this.pendingRecoveryPeers.has(id) || this.pendingInitialRetryPeers.has(id)) && this.redials.has(id)) return;
    void this.dial(id).catch(() => void 0);
  }
  reject(frame, code, neverWritten = this.neverWrittenFrames([{ frame }])) {
    if (frame.id && ["invoke", "link-open"].includes(frame.kind)) this.sentRequests.delete(frame.id);
    this.deliver({
      v: PROTOCOL_VERSION,
      kind: "relay-error",
      ...frame.id ? { id: frame.id } : {},
      ...frame.sharedTask ? { sharedTask: frame.sharedTask } : {},
      ...frame.providerShare ? { providerShare: frame.providerShare } : {},
      ...frame.deviceShare ? { deviceShare: frame.deviceShare } : {},
      payload: {
        code,
        message: code,
        ...frame.dst ? { dst: frame.dst } : {},
        ...neverWritten ? { neverWritten } : {}
      }
    });
  }
  tracksWrites() {
    return this.options.client.delegation?.kind === "shared-task";
  }
  noteWritten(id) {
    if (this.tracksWrites() && this.writtenRequests.size < MAX_WRITTEN_REQUESTS) this.writtenRequests.add(id);
  }
  neverWrittenFrames(queue) {
    if (!this.tracksWrites()) return void 0;
    const frames = {};
    if (this.writtenRequests.size >= MAX_WRITTEN_REQUESTS) return frames;
    for (const { frame } of queue) {
      if (frame.kind === "invoke" && frame.id && !this.writtenRequests.has(frame.id)) frames[frame.id] = (frames[frame.id] ?? 0) + 1;
    }
    return frames;
  }
  trackDrainingChannel(channel) {
    if (this.closed || (channel.bufferedAmount ?? 0) === 0 || this.drainingChannels.has(channel)) return;
    const dropDraining = setTimeout(() => {
      this.drainingChannels.delete(channel);
    }, 2500);
    this.drainingChannels.set(channel, dropDraining);
    unrefTimer(dropDraining);
  }
  adopt(channel, outbound) {
    const deviceId = this.deviceForKey(channel.remoteId);
    if (this.closed || !deviceId) {
      channel.close();
      return;
    }
    const previous = this.peers.get(deviceId);
    const preferredOutbound = this.deviceId < deviceId;
    const now2 = performance.now();
    const takeover = previous && !outbound && now2 - previous.since >= REDIAL_TAKEOVER_MS;
    const crossed = previous && previous.outbound !== outbound && outbound !== preferredOutbound && !takeover;
    const incoming = previous && !outbound && !this.options.client.delegation && !this.delegations.has(deviceId) && previous.channel.path?.() === "relay" && previous.info?.remoteControlEnabled !== false && this.roster.get(deviceId)?.remoteControlEnabled !== false && !!this.options.shouldProbeControllerOpen;
    const confirmed = previous?.lastControllerDataAt !== void 0;
    const established = incoming && !crossed && (confirmed || now2 - previous.since >= 2 * REDIAL_FIRST_MS);
    const trackRedial = incoming && (confirmed || this.options.shouldProbeControllerOpen?.(deviceId));
    const repeated = previous?.declinedRedialAt !== void 0 && now2 - previous.declinedRedialAt >= 2 * REDIAL_FIRST_MS;
    const redial = trackRedial && (previous.relayOffline || repeated || crossed && this.controllerQuiet(previous, now2));
    const recover = established || redial ? this.controllerRedial?.(deviceId) : void 0;
    const crossedRetry = crossed && !outbound && !recover && this.canReplaceSilentRelay(previous, channel, now2);
    const peerRedialed = takeover || !!recover || crossedRetry;
    const retired = crossed && !peerRedialed;
    const peer = { deviceId, key: channel.remoteId, channel, outbound, since: now2, connection: ++this.connections };
    let closed = false;
    channel.onStreamReset?.((surviving) => {
      if (this.closed) return;
      const recovered = [];
      for (const item of surviving) {
        if (item.bytes.length <= 4) continue;
        try {
          const raw = decodeUtf8(item.bytes.subarray(4));
          const frame = JSON.parse(raw);
          recovered.push({
            frame,
            bytes: item.bytes.length - 4,
            ...item.resend ? { resend: true } : {},
            ...item.guard?.wireGuard ? { wireGuard: item.guard.wireGuard } : {},
            ...item.handoffOnClose ? { handoffOnClose: true } : {}
          });
        } catch {
        }
      }
      if (this.peers.get(deviceId) === peer) {
        this.peers.delete(deviceId);
        this.lan?.syncPeers?.();
        this.syncRecoveryCheck();
        this.initialDialFailures.set(deviceId, INITIAL_ONLINE_DIAL_RETRY_FAILURES);
        this.pendingInitialRetryPeers.delete(deviceId);
        this.presence(deviceId, false);
        this.options.onPathChanged?.(deviceId, null);
        if (performance.now() - peer.since >= REDIAL_MAX_MS) this.redialSteps.delete(deviceId);
        this.pendingRedialAttempts.delete(deviceId);
        if (recovered.length > 0) {
          if (this.authorized(deviceId)) {
            const existing = this.pending.get(deviceId) ?? [];
            let added = 0;
            for (const entry of recovered) added += entry.bytes;
            this.pending.set(deviceId, [...recovered, ...existing]);
            this.pendingBytes += added;
            this.pendingRecoveryPeers.add(deviceId);
          } else {
            for (const entry of recovered) {
              if (!entry.resend) this.reject(entry.frame, this.unavailableCode(deviceId));
            }
          }
        }
        if (this.pending.has(deviceId)) {
          if (this.dialing.has(deviceId)) {
            void this.dialing.get(deviceId).catch(() => {
              if (!this.closed && !this.peers.has(deviceId) && !this.pending.has(deviceId) && !this.redials.has(deviceId)) {
                this.pendingRecoveryPeers.delete(deviceId);
                this.scheduleRedial(deviceId);
              }
            });
            return;
          }
          void this.dial(deviceId).catch(() => {
            if (!this.closed && !this.peers.has(deviceId) && !this.pending.has(deviceId)) {
              this.pendingRecoveryPeers.delete(deviceId);
              if (!this.redials.has(deviceId)) this.scheduleRedial(deviceId);
            }
          });
        } else {
          this.pendingRecoveryPeers.delete(deviceId);
          this.scheduleRedial(deviceId);
        }
      } else {
        const live = this.peers.get(deviceId);
        if (live) {
          for (const entry of recovered) {
            this.write(live, entry.frame, entry.resend, entry.wireGuard, entry.handoffOnClose);
          }
        } else if (recovered.length > 0) {
          if (this.authorized(deviceId) && (this.roster.get(deviceId)?.online || this.dialing.has(deviceId))) {
            const existing = this.pending.get(deviceId) ?? [];
            let added = 0;
            for (const entry of recovered) added += entry.bytes;
            this.pending.set(deviceId, [...recovered, ...existing]);
            this.pendingBytes += added;
            this.pendingRecoveryPeers.add(deviceId);
            if (!this.dialing.has(deviceId)) {
              void this.dial(deviceId).catch(() => {
                if (!this.pending.has(deviceId)) {
                  this.pendingRecoveryPeers.delete(deviceId);
                  if (!this.redials.has(deviceId)) this.scheduleRedial(deviceId);
                }
              });
            }
          } else {
            for (const entry of recovered) {
              if (!entry.resend) this.reject(entry.frame, this.unavailableCode(deviceId));
            }
          }
        }
      }
    });
    channel.onClose(() => {
      closed = true;
      this.clearOpenCheck(peer);
      this.trackDrainingChannel(channel);
      const key2 = this.sessionKeys.get(deviceId), attached = key2 === void 0 ? void 0 : this.sessions.get(key2);
      const replaced = this.peers.get(deviceId) !== void 0 && this.peers.get(deviceId) !== peer;
      if (attached?.peer === peer) attached.session.dispose(replaced ? "SESSION_REPLACED" : "DEVICE_OFFLINE");
      if (this.peers.get(deviceId) !== peer) return;
      this.peers.delete(deviceId);
      this.lan?.syncPeers?.();
      this.initialDialFailures.set(deviceId, INITIAL_ONLINE_DIAL_RETRY_FAILURES);
      this.pendingInitialRetryPeers.delete(deviceId);
      this.presence(deviceId, false);
      this.options.onPathChanged?.(deviceId, null);
      if (performance.now() - peer.since >= REDIAL_MAX_MS) this.redialSteps.delete(deviceId);
      this.scheduleRedial(deviceId);
      this.syncRecoveryCheck();
    });
    if (!retired && !closed) {
      this.peers.set(deviceId, peer);
      this.hadConnectedPeer = true;
      this.clearRecoveryCheck();
      if (previous) {
        previous.channel.close();
        this.trackDrainingChannel(previous.channel);
      }
      const savedPreference = this.peerPathPreferences.get(deviceId);
      if (savedPreference) channel.setPathPreference?.(savedPreference);
      channel.onAdopted?.();
    }
    const framesByStream = /* @__PURE__ */ new Map();
    channel.onData((bytes, streamId = 0) => {
      const current = this.peers.get(deviceId);
      if (!current || !this.authorized(deviceId) || current !== peer && this.deviceForKey(peer.key) !== deviceId) {
        channel.close();
        return;
      }
      if (bytes.length) this.notePeerReceived(peer);
      let frames = framesByStream.get(streamId);
      if (!frames) {
        if (framesByStream.size >= 16) {
          const oldest = framesByStream.keys().next().value;
          if (oldest !== void 0) framesByStream.delete(oldest);
        }
        frames = new Frames();
        framesByStream.set(streamId, frames);
      }
      try {
        frames.push(bytes, (frame) => {
          if (this.peers.get(deviceId) !== peer && frame.kind === "presence-changed") return;
          this.fromPeer(peer, frame);
        });
      } catch {
        channel.close();
      }
    });
    if (closed) {
      if (outbound && !this.peers.has(deviceId)) throw new Error("CONNECTION_CLOSED");
      return;
    }
    if (retired) {
      if (!outbound && (trackRedial || this.servingController(previous))) previous.declinedRedialAt ?? (previous.declinedRedialAt = now2);
      channel.close();
      return;
    }
    channel.onDrain?.(() => {
      if (this.peers.get(deviceId) !== peer || !this.drainArmed || this.bufferedAmount > DRAIN_LOW_WATER_BYTES) return;
      this.drainArmed = false;
      this.emit("drain");
    });
    this.pendingRedialAttempts.delete(deviceId);
    this.pendingRecoveryPeers.delete(deviceId);
    this.initialDialFailures.delete(deviceId);
    this.pendingInitialRetryPeers.delete(deviceId);
    this.dialFailures.delete(deviceId);
    this.attachSession(deviceId, peer);
    if (recover) queueMicrotask(() => {
      if (!this.closed && this.peers.get(deviceId) === peer && this.authorized(deviceId) && this.roster.get(deviceId)?.remoteControlEnabled !== false && peer.info?.remoteControlEnabled !== false && (established || confirmed || this.options.shouldProbeControllerOpen?.(deviceId))) recover();
    });
    this.sendPresence(peer);
    for (const item of this.pending.get(deviceId) ?? []) {
      this.pendingBytes -= item.bytes;
      this.write(peer, item.frame, item.resend, item.wireGuard, item.handoffOnClose);
    }
    this.pending.delete(deviceId);
    if (previous && !outbound && (peerRedialed || !previous.outbound)) {
      this.reportLostLinkOpen(deviceId, (connection) => connection === previous.connection);
    } else if (!previous) {
      this.reportLostLinkOpen(deviceId, (connection) => connection !== peer.connection);
    }
    const direct = channel.directAddress?.();
    if (direct) this.options.onDirectAddress?.(deviceId, direct);
    this.options.onPathChanged?.(deviceId, channel.path?.() ?? null);
    this.lan?.syncPeers?.();
    channel.onPathChange?.((path) => {
      if (this.peers.get(deviceId) !== peer) return;
      this.lan?.syncPeers?.();
      const updated = channel.directAddress?.();
      if (updated) this.options.onDirectAddress?.(deviceId, updated);
      this.options.onPathChanged?.(deviceId, path);
    });
  }
  presenceRoute(peer) {
    if (peer.presenceFrames || !this.sessionConfig || !peer.channel.declareSessions || this.sessionScope(peer.deviceId)?.role !== "both") return "frame";
    const key2 = this.sessionKeys.get(peer.deviceId), attached = key2 === void 0 ? void 0 : this.sessions.get(key2);
    if (attached?.peer === peer) return peer.channel.sessionFeatures?.().includes(SESSION_PRESENCE_FEATURE) ? "session" : "frame";
    return "wait";
  }
  sendPresence(peer) {
    const route = this.presenceRoute(peer);
    if (route === "wait") {
      if (peer.presenceWait) return;
      peer.presenceWait = setTimeout(() => {
        peer.presenceWait = void 0;
        if (this.closed || this.peers.get(peer.deviceId) !== peer) return;
        if (this.presenceRoute(peer) === "wait") peer.presenceFrames = true;
        this.sendPresence(peer);
      }, PRESENCE_DECLARATION_WAIT_MS);
      unrefTimer(peer.presenceWait);
      return;
    }
    if (route === "session") {
      try {
        this.sessions.get(this.sessionKeys.get(peer.deviceId)).session.presence(this.info());
      } catch {
      }
      return;
    }
    this.write(peer, { v: PROTOCOL_VERSION, kind: "presence-changed", payload: this.info() });
  }
  peerPresence(peer, value) {
    if (!value || typeof value !== "object" || Array.isArray(value)) return;
    const reported = value, view = this.roster.get(peer.deviceId);
    peer.info = {
      ...reported,
      deviceName: view?.name ?? reported.deviceName,
      selfName: reported.selfName ?? reported.deviceName,
      deviceId: peer.deviceId,
      online: true,
      lastSeenAt: Date.now()
    };
    this.deliver({ v: PROTOCOL_VERSION, kind: "presence-changed", payload: peer.info });
  }
  write(peer, frame, resend = false, wireGuard, handoffOnClose = false) {
    if (wireGuard && !isWsWireGuardAuthorized(wireGuard)) {
      if (wireGuard.replacement === null) return;
      try {
        frame = JSON.parse(wireGuard.replacement);
      } catch {
        return;
      }
      wireGuard = void 0;
      handoffOnClose = true;
    }
    const d = this.options.client.delegation ? this.ownDelegation : this.delegations.get(peer.deviceId);
    if (this.options.client.delegation && !d) return;
    const encodeFramed = (candidate) => {
      if (d) {
        const projected = scopedFrame(d, candidate, this.options.client.delegation ? "guest" : "host", this.options.client.delegation ? peer.deviceId : this.deviceId);
        if (!projected) return null;
        candidate = projected;
      }
      const encoded = utf8(JSON.stringify(candidate));
      if (encoded.length > MAX_FRAME_BYTES) return null;
      const len = new Uint8Array(4);
      new DataView(len.buffer).setUint32(0, encoded.length, false);
      return concatBytes([len, encoded]);
    };
    if (d) {
      const projected = scopedFrame(d, frame, this.options.client.delegation ? "guest" : "host", this.options.client.delegation ? peer.deviceId : this.deviceId);
      if (!projected) return;
      frame = projected;
    }
    const body = utf8(JSON.stringify(frame));
    if (body.length > MAX_FRAME_BYTES) {
      this.reject(frame, "PAYLOAD_TOO_LARGE");
      return;
    }
    if (this.bufferedAmount + body.length + 4 > MAX_CHANNEL_PENDING_BYTES) {
      if (resend) return;
      if (frame.id) this.sentRequests.delete(frame.id);
      this.reject(frame, "BACKPRESSURE");
      return;
    }
    const prefix3 = new Uint8Array(4);
    new DataView(prefix3.buffer).setUint32(0, body.length, false);
    let channelGuard;
    if (wireGuard) {
      let replacementBytes = null;
      if (wireGuard.replacement !== null) {
        try {
          replacementBytes = encodeFramed(JSON.parse(wireGuard.replacement));
        } catch {
          replacementBytes = null;
        }
      }
      channelGuard = createChannelSendGuard(wireGuard, replacementBytes);
    }
    if (frame.kind === "invoke" && frame.id) this.noteWritten(frame.id);
    try {
      if (channelGuard || resend || handoffOnClose) peer.channel.send(concatBytes([prefix3, body]), channelGuard, resend, handoffOnClose);
      else peer.channel.send(concatBytes([prefix3, body]));
      if (frame.kind === "link-open") this.noteLinkOpenWrite(frame, peer);
      if (this.bufferedAmount > DRAIN_LOW_WATER_BYTES) this.drainArmed = true;
    } catch (error) {
      if (!(error instanceof Error) || !error.message.includes("BACKPRESSURE")) throw error;
      if (resend) return;
      if (frame.id) this.sentRequests.delete(frame.id);
      this.reject(frame, "BACKPRESSURE");
    }
  }
  reportLostLinkOpen(deviceId, lost) {
    const last = this.lastLinkOpens.get(deviceId);
    if (!last || last.via === void 0 || !lost(last.via) || !this.sentRequests.has(last.id)) return;
    this.lastLinkOpens.delete(deviceId);
    this.deliver({
      v: PROTOCOL_VERSION,
      kind: "relay-error",
      id: last.id,
      payload: { code: LINK_OPEN_LOST, message: "link-open written to a replaced connection", dst: deviceId }
    });
  }
  servingController(peer) {
    return this.localHello?.remoteControlEnabled === true && peer.info?.remoteControlEnabled === false;
  }
  canReplaceSilentRelay(peer, channel, now2) {
    const id = peer.deviceId;
    if (peer.declinedRedialAt === void 0 || this.options.client.delegation || this.delegations.has(id) || peer.channel.path?.() !== "relay" || channel.path?.() !== "relay" || !this.authorized(id) || peer.channel.usesSharedRelay?.() === false || channel.usesSharedRelay?.() === false) return false;
    const last = this.lastLinkOpens.get(id);
    const waiting = last?.via === peer.connection && this.sentRequests.get(last.id)?.peer === id;
    const opening = (waiting || peer.openAnsweredElsewhere) && peer.lastControllerDataAt === void 0 && this.options.shouldProbeControllerOpen?.(id) && peer.info?.remoteControlEnabled !== false && this.roster.get(id)?.remoteControlEnabled !== false;
    if (!opening && !this.servingController(peer)) return false;
    const rtt = this.peerSnapshot(id, "passive")?.rttMs;
    const quietMs = rtt != null && rtt > 0 ? Math.max(REDIAL_FIRST_MS, 4 * rtt) : 2 * REDIAL_FIRST_MS;
    return now2 - peer.declinedRedialAt >= quietMs;
  }
  controllerQuiet(peer, now2) {
    if (peer.lastControllerDataAt === void 0) return false;
    const rtt = this.peerSnapshot(peer.deviceId, "passive")?.rttMs;
    return rtt != null && rtt > 0 && now2 - peer.lastControllerDataAt >= Math.max(REDIAL_FIRST_MS, 4 * rtt);
  }
  notePeerReceived(peer) {
    if (peer.lastControllerDataAt !== void 0) peer.lastControllerDataAt = performance.now();
    if (peer.openAnsweredElsewhere) peer.openAnsweredElsewhere = false;
    if (peer.relayOffline) peer.relayOffline = false;
    if (peer.declinedRedialAt !== void 0) peer.declinedRedialAt = void 0;
    if (!peer.controllerWait) return;
    peer.controllerWait = void 0;
    this.clearOpenCheck(peer);
  }
  clearOpenCheck(peer) {
    if (!this.openCheck || peer && this.openCheck.peer !== peer) return;
    clearTimeout(this.openCheck.timer);
    this.openCheck = void 0;
  }
  noteLinkOpenWrite(frame, peer) {
    const id = peer.deviceId, last = this.lastLinkOpens.get(id);
    if (!last || last.id !== frame.id || last.via === peer.connection) return;
    last.via = peer.connection;
    peer.openAnsweredElsewhere = false;
    if (!this.options.shouldProbeControllerOpen || !this.uplink || peer.channel.path?.() !== "relay" || peer.channel.usesSharedRelay?.() === false) return;
    peer.controllerWait = { start: performance.now(), generation: this.generation };
    this.checkControllerOpen(id);
  }
  checkControllerOpen(id) {
    const peer = this.peers.get(id), last = this.lastLinkOpens.get(id), uplink = this.uplink;
    const wait = peer?.controllerWait;
    if (!peer || !last || !uplink || !wait || wait.generation !== this.generation || last.via !== peer.connection || !this.options.shouldProbeControllerOpen?.(id) || performance.now() - this.lastControllerProbe < 3e4) return;
    const { start } = wait;
    this.clearOpenCheck();
    const rtt = () => Math.max(this.peerSnapshot(id, "passive")?.rttMs ?? 0, uplink.relayRttMs ?? 0);
    const current = () => peer.controllerWait === wait && !this.closed && this.uplink === uplink && this.peers.get(id) === peer && this.lastLinkOpens.get(id) === last && this.sentRequests.has(last.id) && this.authorized(id) && peer.channel.path?.() === "relay" && peer.channel.usesSharedRelay?.() !== false && this.options.shouldProbeControllerOpen?.(id) === true && performance.now() - start < 15e3;
    const check2 = () => {
      if (this.openCheck?.peer !== peer) return;
      this.clearOpenCheck();
      if (!current() || performance.now() - this.lastControllerProbe < 3e4) return;
      const remaining = Math.max(4e3, 4 * rtt()) - (performance.now() - start);
      if (remaining > 0) {
        arm(remaining);
        return;
      }
      if (this.transport?.relayRoute?.()?.via === "udp") return;
      uplink.probeRelay?.({
        rttMs: rtt(),
        allowRecovery: () => current() && performance.now() - start >= 4 * rtt() && this.peers.size === 1 && this.sentRequests.size === 1 && !this.pending.size && !this.dialing.size && !this.bufferedAmount && !this.sessionKeys.has(id) && this.transport?.relayRoute?.()?.via !== "udp",
        onResult: (result) => {
          if (result === "started") this.lastControllerProbe = performance.now();
          this.options.onControllerProbe?.(result, Math.round(performance.now() - start));
        }
      });
    };
    const arm = (ms) => {
      if (ms + performance.now() - start >= 15e3) return;
      const timer = setTimeout(check2, Math.ceil(ms));
      this.openCheck = { peer, timer };
      unrefTimer(timer);
    };
    arm(Math.max(0, Math.max(4e3, 4 * rtt()) - (performance.now() - start)));
  }
  info() {
    return {
      ...this.localHello,
      deviceId: this.deviceId,
      deviceName: this.localHello?.deviceName ?? "",
      platform: this.localHello?.platform ?? "",
      appVersion: this.localHello?.appVersion ?? "",
      online: true,
      remoteControlEnabled: this.localHello?.remoteControlEnabled ?? false,
      busy: this.localHello?.busy ?? false,
      lastSeenAt: Date.now()
    };
  }
  presence(deviceId, online) {
    if (this.options.client.delegation || this.delegations.has(deviceId) || deviceId.startsWith("guest:")) return;
    if (deviceId === this.deviceId) return;
    const view = this.roster.get(deviceId);
    this.deliver({ v: PROTOCOL_VERSION, kind: "presence-changed", payload: {
      deviceId,
      deviceName: view?.name ?? "",
      selfName: view?.selfName,
      online,
      remoteControlEnabled: online && (view?.remoteControlEnabled ?? false),
      ...online && typeof view?.remoteDesktopEnabled === "boolean" ? { remoteDesktopEnabled: view.remoteDesktopEnabled } : {},
      platform: view?.platform ?? "",
      app: view?.app,
      appVersion: view?.appVersion ?? "",
      busy: online && !!view?.busy,
      lastSeenAt: view?.lastSeenAt ?? Date.now()
    } });
  }
  fromPeer(peer, frame) {
    const d = this.options.client.delegation ? this.ownDelegation : this.delegations.get(peer.deviceId);
    if (this.options.client.delegation && !d) return;
    if (d && frame.kind === "presence-changed") return;
    if (frame.kind === "presence-changed") {
      const reported = frame.payload, view = this.roster.get(peer.deviceId);
      peer.info = {
        ...reported,
        app: reported.app ?? view?.app ?? peer.info?.app,
        deviceName: view?.name ?? reported.deviceName,
        selfName: reported.selfName ?? reported.deviceName,
        deviceId: peer.deviceId,
        online: true,
        lastSeenAt: Date.now()
      };
      this.deliver({ ...frame, payload: peer.info });
      return;
    }
    if (frame.kind === "relay-error") {
      const request = frame.id ? this.sentRequests.get(frame.id) : void 0;
      if (!frame.id || !request || request.peer !== peer.deviceId) return;
      this.sentRequests.delete(frame.id);
      this.deliver({
        ...frame,
        sharedTask: request.sharedTask,
        providerShare: request.providerShare,
        deviceShare: request.deviceShare,
        src: peer.deviceId,
        payload: { ...frame.payload, dst: request.dst }
      });
      return;
    }
    if (d) {
      const projected = scopedFrame(d, frame, this.options.client.delegation ? "host" : "guest", this.options.client.delegation ? peer.deviceId : this.deviceId);
      if (!projected) return;
      if (frame.id && ["invoke-result", "link-accept"].includes(frame.kind)) this.sentRequests.delete(frame.id);
      this.deliver(projected);
      return;
    }
    if (frame.sharedTask !== void 0 || frame.providerShare !== void 0 || frame.deviceShare !== void 0) return;
    if (!ROUTED_KINDS.has(frame.kind) || frame.dst !== this.deviceId) return;
    if (CONTROL_KINDS.has(frame.kind) && !this.localHello?.remoteControlEnabled) {
      this.route({ v: PROTOCOL_VERSION, kind: "relay-error", id: frame.id, dst: peer.deviceId, payload: {
        code: "REMOTE_DISABLED",
        message: "REMOTE_DISABLED",
        dst: this.deviceId
      } });
      return;
    }
    if (this.options.shouldProbeControllerOpen && frame.kind === "link-accept" && frame.id && this.sentRequests.get(frame.id)?.peer === peer.deviceId) {
      const last = this.lastLinkOpens.get(peer.deviceId);
      const current = this.peers.get(peer.deviceId);
      if (last?.id === frame.id && current && last.via === current.connection) {
        if (current === peer) peer.lastControllerDataAt = performance.now();
        else current.openAnsweredElsewhere = true;
      }
    }
    if (frame.id && ["invoke-result", "link-accept"].includes(frame.kind)) this.sentRequests.delete(frame.id);
    this.deliver({ ...frame, src: peer.deviceId });
  }
  deliver(frame) {
    if (this.closed || !this.ready) return;
    if (frame.kind === "presence-changed") {
      const { deviceId, online } = frame.payload;
      this.announcedPresence.set(deviceId, online);
    }
    this.emit("message", { toString: () => JSON.stringify(frame) });
  }
  closeOnIdentityRefusal(reason) {
    this.close(this.identityRefusalCode(reason));
  }
  identityRefusalCode(reason) {
    const handled = this.options.onIdentityRefused?.(reason) === true;
    return reason === "AGENT_NET_CLOSED_4410" && !handled ? 4410 : 1006;
  }
  async confirmRevocation() {
    try {
      await this.options.client.directory?.(AbortSignal.timeout(3e3));
    } catch (error) {
      const code = error?.code;
      if (code === "DEVICE_REVOKED" || code === "PROOF_INVALID" || code === "CERTIFICATE_INVALID" || code === "DEVICE_UNKNOWN") {
        return code;
      }
      return null;
    }
    return null;
  }
  close(code = 1e3) {
    this.closeWithCode(code);
  }
  closeWithCode(code) {
    if (this.closed) return;
    this.closed = true;
    this.generation++;
    this.clearRecoveryCheck();
    clearTimeout(this.openTimer);
    clearTimeout(this.executorExpiry);
    for (const timer of this.drainingChannels.values()) clearTimeout(timer);
    this.notificationAbort.abort();
    this.notifyQueue = [];
    for (const timer of this.redials.values()) clearTimeout(timer);
    this.redials.clear();
    this.clearOpenCheck();
    this.lan?.close();
    this.lan = null;
    this.lanCandidates.clear();
    this.rememberedCandidates.clear();
    this.openingRelay = null;
    this.connectingRelay = null;
    if (this.directoryRefresh) clearInterval(this.directoryRefresh);
    this.directoryRefresh = void 0;
    if (this.reconnect) clearTimeout(this.reconnect);
    this.reconnect = null;
    this.relayConnectAttempts = 0;
    this.lastRelayConnectMs = null;
    this.uplink?.close();
    this.uplink = null;
    clearTimeout(this.switchTimer);
    this.closeRetiredUplinks();
    for (const peer of this.peers.values()) {
      if (peer.presenceWait) clearTimeout(peer.presenceWait);
      peer.channel.close();
    }
    this.peers.clear();
    this.drainingChannels.clear();
    this.pending.clear();
    this.pendingRedialAttempts.clear();
    this.pendingRecoveryPeers.clear();
    this.initialDialFailures.clear();
    this.pendingInitialRetryPeers.clear();
    this.pendingBytes = 0;
    this.sentRequests.clear();
    this.writtenRequests.clear();
    const transportClosed = this.transport?.close() ?? Promise.resolve();
    this.observeShutdown(transportClosed, this.dialing.values());
    void Promise.all([transportClosed.catch(() => void 0), code]).then(([, status]) => this.emit("close", status, ""));
  }
  terminate() {
    this.close(1006);
  }
};

// ../../packages/agent-net/src/portableClient.ts
var UDP_RELAY_HEADER = "x-agent-net-udp";
var UDP_RELAY_VERSION = "2";
function udpCredentialsAllowed(wsUrl) {
  return /^wss:\/\//i.test(wsUrl) || /^ws:\/\/(127\.0\.0\.1|localhost|\[::1\])(:\d+)?(\/|$)/i.test(wsUrl);
}
function udpCredentials(value) {
  if (!value || typeof value !== "object") return null;
  const { session, key: key2, probe } = value;
  if (typeof session !== "string" || typeof key2 !== "string") return null;
  try {
    const sessionBytes = fromBase64Url(session), keyBytes = fromBase64Url(key2);
    if (sessionBytes.length !== 8 || keyBytes.length !== 32) return null;
    return probe === true ? { session: sessionBytes, key: keyBytes, probe: true } : { session: sessionBytes, key: keyBytes };
  } catch {
    return null;
  }
}
var PortableAgentNetClientError = class extends Error {
  constructor(status, code, retryDelayMs) {
    super(code);
    __publicField(this, "status", status);
    __publicField(this, "code", code);
    __publicField(this, "retryDelayMs", retryDelayMs);
  }
};
function requestError(response, result, fallback) {
  const code = result?.error?.code;
  const retryAfter = response.headers.get("retry-after")?.trim();
  let delay;
  if (retryAfter && (response.status === 429 || response.status === 503)) {
    const serverTime = Date.parse(response.headers.get("date") ?? "");
    const ms = /^\d+$/.test(retryAfter) ? Number(retryAfter) * 1e3 : Date.parse(retryAfter) - (Number.isFinite(serverTime) ? serverTime : Date.now());
    if (Number.isFinite(ms)) delay = Math.min(1500, Math.max(200, ms));
  }
  return new PortableAgentNetClientError(response.status, typeof code === "string" && /^[A-Z0-9_]{1,80}$/.test(code) ? code : fallback, delay);
}
function waitForChunkRetry(delay, signal) {
  return new Promise((resolve, reject) => {
    const abort = () => {
      clearTimeout(timer);
      reject(new Error("MEDIA_CANCELLED"));
    };
    const timer = setTimeout(() => {
      signal?.removeEventListener("abort", abort);
      resolve();
    }, delay);
    if (signal?.aborted) abort();
    else signal?.addEventListener("abort", abort, { once: true });
  });
}
var STORAGE_UNREACHABLE = /* @__PURE__ */ Symbol("storage unreachable");
function fetchBody(body) {
  if (body.buffer instanceof ArrayBuffer && body.byteOffset === 0 && body.byteLength === body.buffer.byteLength) {
    return body;
  }
  return new Uint8Array(body);
}
var DIRECT_STORAGE_RETRY_MS = 10 * 6e4;
var DIRECT_READ_HEADER_TIMEOUT_MS = 6e3;
var DIRECT_READ_BODY_IDLE_TIMEOUT_MS = 6e4;
var RELAY_QUEUE_STALL_MS = 1e3;
var RELAY_SEND_DEAD_MS = 45e3;
var HANDSHAKE_TIMEOUT_MS = 1e4;
var SLOW_HANDSHAKE_TIMEOUT_MS = 2e4;
var SLOW_HANDSHAKE_AFTER_TIMEOUTS = 2;
function isRetryableDirectStatus(status) {
  return status === 408 || status === 429 || status !== void 0 && status >= 500;
}
function isNonRetryableReadError(error) {
  const message = error instanceof Error ? error.message : "";
  return message === "INVALID_MEDIA_RANGE" || message === "INVALID_MEDIA_CHUNK" || message === "INVALID_MEDIA_HEADER" || message === "MEDIA_CANCELLED" || message === "MEDIA_CLOSED" || message === "AGENT_NET_OWNER_CHANGED";
}
function readChunkWithSignal(reader, abortSignal) {
  if (abortSignal.aborted) return Promise.reject(abortSignal.reason ?? new Error("ABORTED"));
  return new Promise((resolve, reject) => {
    const onAbort = () => reject(abortSignal.reason ?? new Error("ABORTED"));
    abortSignal.addEventListener("abort", onAbort, { once: true });
    reader.read().then(
      (chunk) => {
        abortSignal.removeEventListener("abort", onAbort);
        resolve(chunk);
      },
      (error) => {
        abortSignal.removeEventListener("abort", onAbort);
        reject(error);
      }
    );
  });
}
async function readStreamBytes(stream) {
  const reader = stream.getReader(), chunks = [];
  for (; ; ) {
    const next = await reader.read();
    if (next.done) return concatBytes(chunks);
    chunks.push(next.value);
  }
}
function trackStreamUse(source) {
  const reader = source.getReader();
  const state = {
    used: false,
    stream: new ReadableStream({
      pull: async (controller) => {
        state.used = true;
        const next = await reader.read();
        if (next.done) controller.close();
        else controller.enqueue(next.value);
      },
      cancel: (reason) => {
        state.used = true;
        void reader.cancel(reason).catch(() => void 0);
      }
    }, { highWaterMark: 0 })
  };
  return state;
}
function responseWithStream(source, stream) {
  const init = { status: source.status, statusText: source.statusText, headers: source.headers };
  const native = new Response(stream, init);
  if (typeof native.body?.getReader === "function") return native;
  const response = new Response(null, init);
  let current = trackStreamUse(stream);
  const assertUnused = () => {
    if (current.used || current.stream.locked) throw new TypeError("Already read");
  };
  const read = async () => {
    assertUnused();
    current.used = true;
    return readStreamBytes(current.stream);
  };
  const text2 = async () => new TextDecoder().decode(await read());
  return Object.defineProperties(response, {
    body: { get: () => current.stream },
    bodyUsed: { get: () => current.used },
    arrayBuffer: { value: async () => (await read()).buffer },
    text: { value: text2 },
    json: { value: async () => JSON.parse(await text2()) },
    blob: { value: async () => new Response(await read(), init).blob() },
    clone: { value: () => {
      assertUnused();
      const [own, copy] = current.stream.tee();
      current = trackStreamUse(own);
      return responseWithStream(source, copy);
    } }
  });
}
function prependFirstChunkResponse(response, firstChunk, reader, controller) {
  let pendingFirst = firstChunk;
  let activeReader = reader;
  const stream = new ReadableStream({
    pull: async (streamController) => {
      if (pendingFirst !== null) {
        const chunk = pendingFirst;
        pendingFirst = null;
        if (chunk.byteLength > 0) {
          streamController.enqueue(chunk);
          return;
        }
      }
      if (!activeReader) {
        streamController.close();
        return;
      }
      const next = await readChunkWithSignal(activeReader, controller.signal);
      if (next.done) {
        activeReader = null;
        streamController.close();
        return;
      }
      streamController.enqueue(next.value);
    },
    cancel: async () => {
      pendingFirst = null;
      controller.abort();
      const current = activeReader;
      activeReader = null;
      if (current) await current.cancel().catch(() => void 0);
    }
  });
  return responseWithStream(response, stream);
}
var PortableAgentNetClient = class {
  constructor(base, signer, certificate, rootPublicKey, options) {
    __publicField(this, "signer", signer);
    __publicField(this, "rootPublicKey", rootPublicKey);
    __publicField(this, "options", options);
    __publicField(this, "base");
    __publicField(this, "identity");
    __publicField(this, "activeCertificate");
    __publicField(this, "directUploads", /* @__PURE__ */ new Map());
    __publicField(this, "directReads", /* @__PURE__ */ new Map());
    __publicField(this, "mediaRoute");
    __publicField(this, "clockOffsets");
    __publicField(this, "seenRouteGeneration");
    __publicField(this, "directUnreachableUntil", 0);
    __publicField(this, "handshakeTimeoutStreak", 0);
    const url = new URL(base);
    if (url.username || url.password || url.search || url.hash || url.protocol !== "https:" && !(url.protocol === "http:" && (options.ownerPinnedHttp || ["localhost", "127.0.0.1", "[::1]"].includes(url.hostname)))) {
      throw new Error("SECURE_AGENT_NET_URL_REQUIRED");
    }
    this.base = stripTrailingSlashes(base);
    this.mediaRoute = options.mediaRoute ?? new DirectMediaRouteState(options.now ?? Date.now);
    this.clockOffsets = options.clockOffsets ?? sharedAgentNetClockOffsets;
    this.seenRouteGeneration = this.mediaRoute.generation;
    this.identity = signer.identity;
    const d = options.delegation;
    if (!options.verifyCertificate(rootPublicKey, certificate) || !d && (certificate.deviceId !== this.identity.deviceId || certificate.signingKey !== this.identity.signingKey || certificate.transportKey !== this.identity.transportKey) || d && (!options.verifyDelegation?.(rootPublicKey, d) || d.guestDeviceId !== this.identity.deviceId || d.guestSigningKey !== this.identity.signingKey || d.guestTransportKey !== this.identity.transportKey || d.issuerCertificate.signature !== certificate.signature)) {
      throw new Error("IDENTITY_CERTIFICATE_MISMATCH");
    }
    this.activeCertificate = Object.freeze({ ...certificate });
  }
  get delegation() {
    return this.options.delegation;
  }
  get certificate() {
    return this.activeCertificate;
  }
  replaceCredentials(signer, certificate) {
    this.options.assertCurrent();
    if (!this.options.verifyCertificate(this.rootPublicKey, certificate) || certificate.networkId !== this.certificate.networkId || certificate.subject !== this.certificate.subject || certificate.deviceId !== this.identity.deviceId || certificate.signingKey !== this.identity.signingKey || certificate.transportKey !== this.identity.transportKey || signer.identity.deviceId !== this.identity.deviceId || signer.identity.signingKey !== this.identity.signingKey || signer.identity.transportKey !== this.identity.transportKey) {
      throw new Error("AGENT_NET_IDENTITY_CHANGED");
    }
    this.signer = signer;
    this.activeCertificate = Object.freeze({ ...certificate });
  }
  path(resource) {
    return "/api/agent-net" + (this.delegation ? "/guest" : "") + resource;
  }
  clockOffsetStore() {
    return this.clockOffsets;
  }
  clockOffsetMs() {
    return this.clockOffsets.offsetMs(this.base);
  }
  proofNow() {
    return this.clockOffsets.proofNow(this.base);
  }
  syncClockOffsetFromDate(rawDate, signedOffsetMs) {
    return this.clockOffsets.syncFromDateHeader(this.base, rawDate, signedOffsetMs);
  }
  syncClockOffset(response, signedOffsetMs) {
    if (response.redirected) {
      return signedOffsetMs !== void 0 && this.clockOffsets.hasDiverged(this.base, signedOffsetMs);
    }
    return this.syncClockOffsetFromDate(extractDateHeader(response.headers), signedOffsetMs);
  }
  async header(method, path, body = "", now2 = this.proofNow()) {
    this.options.assertCurrent();
    const entropy = await this.signer.random();
    this.options.assertCurrent();
    if (fromBase64Url(entropy).length < 18) throw new Error("INVALID_NATIVE_RANDOM");
    const plain = { at: now2, nonce: entropy.slice(0, 24) };
    const hash = this.options.sha256(typeof body === "string" ? utf8(body) : body);
    const signature = await this.signer.sign(requestPayload(method, this.delegation ? guestRequestPath(path, this.delegation.networkId, this.delegation.id) : path, hash, plain));
    this.options.assertCurrent();
    return (this.delegation ? "AgentNetGuest " : "AgentNet ") + toBase64Url(utf8(JSON.stringify({
      ...this.delegation ? { networkId: this.delegation.networkId, delegationId: this.delegation.id } : { certificate: this.certificate },
      proof: { ...plain, signature }
    })));
  }
  async request(method, resource, input, options) {
    return this.requestWithClockRetry(method, resource, input, options, options?.retryClockSkew === false);
  }
  async requestWithClockRetry(method, resource, input, options, retriedClockSkew) {
    const path = this.path(resource), body = input === void 0 ? "" : JSON.stringify(input);
    const signedOffset = this.clockOffsetMs();
    const authorization = await this.header(method, path, body);
    this.options.assertCurrent();
    options?.assertCurrent?.();
    const controller = new AbortController(), timer = setTimeout(() => controller.abort(), 1e4);
    const abort = () => controller.abort();
    if (options?.signal?.aborted) controller.abort();
    else options?.signal?.addEventListener("abort", abort, { once: true });
    const readTransport = async (read, response) => {
      try {
        return await read();
      } catch (error) {
        this.options.assertCurrent();
        if (!options?.signal?.aborted) {
          if (response && !response.ok) throw requestError(response, void 0, "AGENT_NET_REQUEST_FAILED");
          if (controller.signal.aborted) throw new PortableAgentNetClientError(0, "AGENT_NET_REQUEST_TIMEOUT");
          if (error instanceof TypeError || error?.name === "AbortError") {
            throw new PortableAgentNetClientError(0, "AGENT_NET_NETWORK_ERROR");
          }
        }
        throw error;
      }
    };
    let shouldRetryClockSkew = false;
    try {
      const response = await readTransport(() => (this.options.fetch ?? fetch)(this.base + path, {
        method,
        headers: { authorization, ...body ? { "content-type": "application/json" } : {} },
        ...body ? { body } : {},
        redirect: "error",
        signal: controller.signal
      }));
      this.options.assertCurrent();
      const clockAdjusted = this.syncClockOffset(response, signedOffset);
      const result = await readTransport(() => response.json(), response);
      this.options.assertCurrent();
      if (!response.ok) {
        const err = requestError(response, result, "AGENT_NET_REQUEST_FAILED");
        if (!retriedClockSkew && response.status === 401 && err.code === "PROOF_INVALID" && clockAdjusted) {
          shouldRetryClockSkew = true;
        } else {
          throw err;
        }
      } else {
        return result;
      }
    } finally {
      clearTimeout(timer);
      options?.signal?.removeEventListener("abort", abort);
    }
    if (shouldRetryClockSkew) {
      return this.requestWithClockRetry(method, resource, input, options, true);
    }
    throw new PortableAgentNetClientError(401, "PROOF_INVALID");
  }
  trustedDirectory(devices, delegations, requests = []) {
    return devices.every((view) => {
      const c = view?.certificate;
      return c && this.options.verifyCertificate(this.rootPublicKey, c, c.issuedAt) && c.issuedAt <= Date.now() + 3e4 && c.networkId === this.certificate.networkId && c.subject === this.certificate.subject;
    }) && delegations.every((delegation) => this.options.verifyDelegation?.(this.rootPublicKey, delegation) && delegation.networkId === this.certificate.networkId && delegationVisibleTo(delegation, this.identity, this.delegation)) && requests.length <= 512 && (!this.delegation || requests.length === 0) && requests.every((request) => delegationRequestPolicyValid(request, this.certificate));
  }
  async directory(signal) {
    const result = await this.request("GET", "/directory", void 0, signal ? { signal } : void 0);
    if (result.rootPublicKey !== this.rootPublicKey || !Array.isArray(result.devices) || !this.trustedDirectory(result.devices, [])) {
      throw new Error("UNTRUSTED_DIRECTORY");
    }
    return result.devices;
  }
  async mediaRequest(method, resource, consume, body, range2, signal, extraHeaders = {}, beforeSend) {
    return this.mediaRequestWithClockRetry(method, resource, consume, body, range2, signal, extraHeaders, beforeSend, false);
  }
  async mediaRequestWithClockRetry(method, resource, consume, body, range2, signal, extraHeaders, beforeSend, retriedClockSkew, deadlineAt) {
    const path = this.path(resource), signedOffset = this.clockOffsetMs(), authorization = await this.header(method, path, body);
    this.options.assertCurrent();
    beforeSend?.();
    const activeDeadline = deadlineAt ?? performance.now() + 6e4;
    const remainingMs = activeDeadline - performance.now();
    if (remainingMs <= 0) throw new PortableAgentNetClientError(0, "AGENT_NET_REQUEST_TIMEOUT");
    const controller = new AbortController();
    let timer = setTimeout(() => controller.abort(), remainingMs);
    const onByteProgress = (bytes) => {
      if (controller.signal.aborted || !Number.isFinite(bytes) || bytes <= 0) return;
      clearTimeout(timer);
      timer = setTimeout(() => controller.abort(), 6e4);
    };
    const abort = () => controller.abort();
    if (signal?.aborted) controller.abort();
    else signal?.addEventListener("abort", abort, { once: true });
    let shouldRetryClockSkew = false;
    try {
      const response = await (this.options.fetch ?? fetch)(this.base + path, { method, headers: {
        authorization,
        ...body ? { "content-type": "application/octet-stream", "x-agent-net-content-sha256": this.options.sha256(body) } : {},
        ...range2 ? { range: range2 } : {},
        ...extraHeaders
      }, ...body ? { body: fetchBody(body) } : {}, redirect: "error", signal: controller.signal });
      this.options.assertCurrent();
      const clockAdjusted = this.syncClockOffset(response, signedOffset);
      if (!response.ok) {
        const errorBody = await response.json().catch(() => void 0);
        this.options.assertCurrent();
        if (signal?.aborted) throw new Error("MEDIA_CANCELLED");
        const err = requestError(response, errorBody, "AGENT_NET_MEDIA_REQUEST_FAILED");
        if (!retriedClockSkew && response.status === 401 && err.code === "PROOF_INVALID" && clockAdjusted && activeDeadline - performance.now() > 0) {
          shouldRetryClockSkew = true;
        } else {
          throw err;
        }
      } else {
        const result = await consume(response, onByteProgress);
        this.options.assertCurrent();
        return result;
      }
    } catch (error) {
      if (method !== "PUT" || error instanceof PortableAgentNetClientError) throw error;
      this.options.assertCurrent();
      beforeSend?.();
      if (signal?.aborted) throw new Error("MEDIA_CANCELLED");
      if (controller.signal.aborted) throw new PortableAgentNetClientError(0, "AGENT_NET_REQUEST_TIMEOUT");
      if (error instanceof TypeError || error?.name === "AbortError") {
        throw new PortableAgentNetClientError(0, "AGENT_NET_NETWORK_ERROR");
      }
      throw error;
    } finally {
      clearTimeout(timer);
      signal?.removeEventListener("abort", abort);
      controller.abort();
    }
    if (shouldRetryClockSkew) {
      return this.mediaRequestWithClockRetry(method, resource, consume, body, range2, signal, extraHeaders, beforeSend, true, activeDeadline);
    }
    throw new PortableAgentNetClientError(401, "PROOF_INVALID");
  }
  async createMedia(recipient, size, signal) {
    const created = await this.request("POST", "/media", {
      recipient,
      size,
      chunkFormat: "binary-v1",
      ...this.options.md5 && this.directReachable() ? { transfer: MEDIA_TRANSFER_DIRECT } : {}
    }, { signal });
    if (created.transfer === MEDIA_TRANSFER_DIRECT && this.options.md5) {
      if (this.directUploads.size >= 64) this.directUploads.delete(this.directUploads.keys().next().value);
      this.directUploads.set(created.id, { preferAccelerate: created.preferAccelerate === true });
    }
    return { id: created.id, chunkBytes: created.chunkBytes };
  }
  nowMs() {
    return this.options.now ? this.options.now() : Date.now();
  }
  syncRouteGeneration() {
    const generation = this.mediaRoute.generation;
    if (generation !== this.seenRouteGeneration) {
      this.seenRouteGeneration = generation;
      this.directUnreachableUntil = 0;
      this.directReads.clear();
    }
  }
  directReachable() {
    this.syncRouteGeneration();
    return this.nowMs() >= this.directUnreachableUntil;
  }
  directUnreachable() {
    this.directUnreachableUntil = this.nowMs() + DIRECT_STORAGE_RETRY_MS;
    this.directReads.clear();
  }
  resetMediaRoutes() {
    this.mediaRoute.reset();
    this.seenRouteGeneration = this.mediaRoute.generation;
    this.directUnreachableUntil = 0;
    this.directReads.clear();
  }
  directUploadChunkLimit(id, chunkBytes, totalSize, written) {
    const upload = this.directUploads.get(id);
    if (written === 0 && totalSize > DIRECT_UPLOAD_PROBE_THRESHOLD_BYTES && upload && this.mediaRoute.shouldProbeFirstChunk(upload.preferAccelerate)) {
      return Math.min(chunkBytes, DIRECT_UPLOAD_PROBE_CHUNK_BYTES);
    }
    return chunkBytes;
  }
  directGrant(value) {
    return parseDirectMediaGrant(value, new URL(this.base).protocol === "http:");
  }
  async sendDirectUpload(target, body, timeoutMs, signal) {
    this.options.assertCurrent();
    const startedAt = this.nowMs();
    if (this.options.directUpload) {
      let result;
      try {
        result = await this.options.directUpload(target, body, { timeoutMs, signal });
      } catch (error) {
        if (signal?.aborted) throw error;
        this.options.assertCurrent();
        return { ok: false, unreachable: true, retryable: true };
      }
      this.options.assertCurrent();
      if (result.status >= 200 && result.status < 300) {
        return { ok: true, elapsedMs: Math.max(0, this.nowMs() - startedAt) };
      }
      const rejected = new PortableAgentNetClientError(result.status, "MEDIA_STORAGE_REJECTED");
      return { ok: false, rejected, unreachable: false, retryable: isRetryableDirectStatus(result.status) };
    }
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), timeoutMs);
    const abort = () => controller.abort();
    if (signal?.aborted) controller.abort();
    else signal?.addEventListener("abort", abort, { once: true });
    try {
      let response;
      try {
        response = await (this.options.fetch ?? fetch)(target.url, {
          method: target.method,
          headers: target.headers,
          body: fetchBody(body),
          redirect: "error",
          signal: controller.signal
        });
      } catch (error) {
        if (signal?.aborted) throw error;
        this.options.assertCurrent();
        return { ok: false, unreachable: true, retryable: true };
      }
      this.options.assertCurrent();
      await response.body?.cancel().catch(() => void 0);
      if (response.ok) return { ok: true, elapsedMs: Math.max(0, this.nowMs() - startedAt) };
      const rejected = requestError(response, void 0, "MEDIA_STORAGE_REJECTED");
      return { ok: false, rejected, unreachable: false, retryable: isRetryableDirectStatus(response.status) };
    } finally {
      clearTimeout(timer);
      signal?.removeEventListener("abort", abort);
      controller.abort();
    }
  }
  async putDirectMediaChunk(id, offset, body, signal, guard) {
    this.syncRouteGeneration();
    const resource = "/media/" + encodeURIComponent(id);
    const md5 = toBase64Url(this.options.md5(body)).replace(/-/g, "+").replace(/_/g, "/") + "==";
    let grant;
    try {
      const response = await this.request("POST", resource + "/upload", { offset, size: body.length, md5 }, { signal, assertCurrent: guard });
      grant = this.directGrant(response);
    } catch (error) {
      if (error instanceof PortableAgentNetClientError && (error.status === 429 || error.status === 503)) return error;
      throw error;
    }
    guard();
    const noAccelerateTimeoutMs = this.options.directUploadTimeoutMs ?? DIRECT_UPLOAD_DEFAULT_TIMEOUT_MS;
    const fallbackTimeoutMs = this.options.directUploadTimeoutMs ?? DIRECT_UPLOAD_FALLBACK_TIMEOUT_MS;
    const primaryCutoffMs = this.options.directUploadPrimaryCutoffMs ? this.options.directUploadPrimaryCutoffMs(body.length) : directUploadPrimaryCutoffMs(body.length);
    const useAccelerateFirst = !!grant.accelerate && this.mediaRoute.prefersAccelerate(grant.preferAccelerate);
    const firstTarget = useAccelerateFirst ? grant.accelerate : grant.request;
    const firstTimeoutMs = !grant.accelerate ? noAccelerateTimeoutMs : useAccelerateFirst ? fallbackTimeoutMs : primaryCutoffMs;
    const firstAttempt = await this.sendDirectUpload(firstTarget, body, firstTimeoutMs, signal);
    guard();
    let result = await this.request("POST", resource + "/commit", void 0, { signal, assertCurrent: guard });
    guard();
    if (result.received === offset + body.length) {
      if (useAccelerateFirst) this.mediaRoute.noteAccelerateHealthy();
      else this.mediaRoute.notePrimaryUploadOutcome(body.length, firstAttempt.ok ? firstAttempt.elapsedMs : 0, !!grant.accelerate);
      if (result.complete) this.directUploads.delete(id);
      return result;
    }
    let primaryAttempt = useAccelerateFirst ? void 0 : firstAttempt;
    if (result.received === offset && grant.accelerate && !firstAttempt.ok && (useAccelerateFirst || firstAttempt.retryable)) {
      const secondTarget = useAccelerateFirst ? grant.request : grant.accelerate;
      if (useAccelerateFirst) this.mediaRoute.clearAccelerate();
      const secondAttempt = await this.sendDirectUpload(secondTarget, body, fallbackTimeoutMs, signal);
      if (useAccelerateFirst) primaryAttempt = secondAttempt;
      guard();
      result = await this.request("POST", resource + "/commit", void 0, { signal, assertCurrent: guard });
      guard();
      if (result.received === offset + body.length) {
        if (useAccelerateFirst) this.mediaRoute.notePrimaryHealthy();
        else this.mediaRoute.preferAccelerate();
        if (result.complete) this.directUploads.delete(id);
        return result;
      }
    }
    const finalAttempt = primaryAttempt ?? firstAttempt;
    if (!finalAttempt.ok && finalAttempt.unreachable && result.received === offset) {
      this.directUploads.delete(id);
      this.directUnreachable();
      return STORAGE_UNREACHABLE;
    }
    const rejected = !finalAttempt.ok ? finalAttempt.rejected : void 0;
    if (result.received === offset && (rejected?.status === 429 || rejected?.status === 503)) return rejected;
    if (result.received !== offset + body.length) throw rejected ?? new PortableAgentNetClientError(0, "MEDIA_OFFSET_MISMATCH");
    if (result.complete) this.directUploads.delete(id);
    return result;
  }
  async putMediaChunk(id, offset, body, signal, assertCurrent) {
    if (!Number.isSafeInteger(offset) || offset < 0 || body.length < 1 || body.length > MAX_MEDIA_BINARY_CHUNK_BYTES) throw new Error("INVALID_MEDIA_CHUNK");
    const guard = () => {
      this.options.assertCurrent();
      assertCurrent?.();
      if (signal?.aborted) throw new Error("MEDIA_CANCELLED");
    };
    const write = async () => {
      guard();
      if (this.directUploads.has(id)) {
        const result = await this.putDirectMediaChunk(id, offset, body, signal, guard);
        if (result !== STORAGE_UNREACHABLE) return result;
      }
      try {
        return await this.mediaRequest(
          "PUT",
          "/media/" + encodeURIComponent(id) + "?offset=" + offset,
          (response) => response.json(),
          body,
          void 0,
          signal,
          {},
          guard
        );
      } catch (error) {
        if (error instanceof PortableAgentNetClientError && (error.status === 429 && (error.code === "MEDIA_UPLOAD_BUSY" || error.code === "TOO_MANY_REQUESTS") || error.status === 503 && error.code === "SERVER_CLOSING")) return error;
        throw error;
      }
    };
    const first = await write();
    guard();
    if (!(first instanceof PortableAgentNetClientError)) return first;
    await waitForChunkRetry(first.retryDelayMs ?? 200, signal);
    const second = await write();
    guard();
    if (second instanceof PortableAgentNetClientError) throw second;
    return second;
  }
  async fetchDirectReadHeaders(target, range2, signal, timeoutMs, options = {}) {
    this.options.assertCurrent();
    const callerSignal = options.callerSignal ?? signal;
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), timeoutMs);
    const abort = () => controller.abort();
    if (signal?.aborted) controller.abort();
    else signal?.addEventListener("abort", abort, { once: true });
    let keepAliveReader;
    try {
      let response;
      try {
        response = await (this.options.fetch ?? fetch)(target.url, {
          method: target.method,
          headers: { ...target.headers, range: range2 },
          redirect: "error",
          signal: controller.signal
        });
      } catch (error) {
        controller.abort();
        if (callerSignal?.aborted) throw error;
        this.options.assertCurrent();
        return { outcome: { kind: "unreachable" }, controller };
      }
      this.options.assertCurrent();
      if (response.status === 403) {
        await response.body?.cancel().catch(() => void 0);
        controller.abort();
        return { outcome: { kind: "refused", response }, controller };
      }
      if (!response.ok && response.status !== 206) {
        await response.body?.cancel().catch(() => void 0);
        controller.abort();
        return { outcome: { kind: "httpError", status: response.status }, controller };
      }
      if (!options.awaitFirstChunk || typeof response.body?.getReader !== "function") {
        return { outcome: { kind: "ok", response }, controller };
      }
      const reader = response.body.getReader();
      keepAliveReader = reader;
      let first;
      try {
        first = await readChunkWithSignal(reader, controller.signal);
      } catch (error) {
        await reader.cancel().catch(() => void 0);
        controller.abort();
        keepAliveReader = void 0;
        if (callerSignal?.aborted) throw error;
        this.options.assertCurrent();
        return { outcome: { kind: "unreachable" }, controller };
      }
      keepAliveReader = void 0;
      if (first.done) {
        return {
          outcome: {
            kind: "ok",
            response: new Response(null, { status: response.status, statusText: response.statusText, headers: response.headers })
          },
          controller
        };
      }
      return {
        outcome: { kind: "ok", response: prependFirstChunkResponse(response, first.value, reader, controller) },
        controller
      };
    } finally {
      clearTimeout(timer);
      signal?.removeEventListener("abort", abort);
      if (keepAliveReader) void keepAliveReader.cancel().catch(() => void 0);
    }
  }
  async consumeDirectRead(response, controller, consume, signal) {
    const startedAt = this.nowMs();
    const idleTimeoutMs = this.options.directReadBodyTimeoutMs ?? DIRECT_READ_BODY_IDLE_TIMEOUT_MS;
    let totalBytes = 0;
    let timer = setTimeout(() => controller.abort(), idleTimeoutMs);
    const onByteProgress = (bytes) => {
      if (controller.signal.aborted || !Number.isFinite(bytes) || bytes <= 0) return;
      totalBytes += bytes;
      clearTimeout(timer);
      timer = setTimeout(() => controller.abort(), idleTimeoutMs);
    };
    const abort = () => controller.abort();
    if (signal?.aborted) controller.abort();
    else signal?.addEventListener("abort", abort, { once: true });
    try {
      const value = await consume(response, onByteProgress);
      this.options.assertCurrent();
      const declaredLength = Number(response.headers.get("content-length") ?? "");
      const measuredBytes = totalBytes > 0 ? totalBytes : Number.isFinite(declaredLength) && declaredLength > 0 ? declaredLength : 0;
      return { value, bytes: measuredBytes, elapsedMs: Math.max(0, this.nowMs() - startedAt) };
    } finally {
      clearTimeout(timer);
      signal?.removeEventListener("abort", abort);
      controller.abort();
    }
  }
  hedgedDirectReadHeaders(primary, accelerate, range2, signal, timeoutMs) {
    const hedgeDelayMs = this.options.directReadHedgeDelayMs ?? DIRECT_READ_HEDGE_DELAY_MS;
    return new Promise((resolve, reject) => {
      const primaryAbort = new AbortController();
      const accelerateAbort = new AbortController();
      let settled = false;
      let accelerateStarted = false;
      let primaryOutcome;
      let accelerateOutcome;
      let hedgeTimer;
      const cleanup = () => {
        if (hedgeTimer !== void 0) {
          clearTimeout(hedgeTimer);
          hedgeTimer = void 0;
        }
        signal?.removeEventListener("abort", onCallerAbort);
      };
      const finishResolve = (value) => {
        if (settled) {
          if (value.outcome.kind === "ok") void value.outcome.response.body?.cancel().catch(() => void 0);
          value.controller?.abort();
          return;
        }
        settled = true;
        cleanup();
        resolve(value);
      };
      const finishReject = (error) => {
        if (settled) return;
        settled = true;
        cleanup();
        primaryAbort.abort();
        accelerateAbort.abort();
        reject(error);
      };
      const onCallerAbort = () => {
        primaryAbort.abort();
        accelerateAbort.abort();
        finishReject(signal?.reason ?? new Error("MEDIA_CANCELLED"));
      };
      if (signal?.aborted) {
        onCallerAbort();
        return;
      }
      signal?.addEventListener("abort", onCallerAbort, { once: true });
      const maybeFinishAfterBoth = () => {
        if (settled || !primaryOutcome || !accelerateStarted || !accelerateOutcome) return;
        if (primaryOutcome.kind === "refused") {
          finishResolve({ outcome: primaryOutcome, viaAccelerate: false });
          return;
        }
        if (primaryOutcome.kind === "httpError" && !isRetryableDirectStatus(primaryOutcome.status)) {
          finishResolve({ outcome: primaryOutcome, viaAccelerate: false });
          return;
        }
        if (primaryOutcome.kind === "httpError") {
          finishResolve({ outcome: primaryOutcome, viaAccelerate: false });
          return;
        }
        finishResolve({ outcome: { kind: "unreachable" }, viaAccelerate: false });
      };
      const startAccelerate = () => {
        if (settled || accelerateStarted) return;
        accelerateStarted = true;
        if (hedgeTimer !== void 0) {
          clearTimeout(hedgeTimer);
          hedgeTimer = void 0;
        }
        void this.fetchDirectReadHeaders(accelerate, range2, accelerateAbort.signal, timeoutMs, {
          awaitFirstChunk: true,
          callerSignal: signal
        }).then(({ outcome, controller }) => {
          if (settled) {
            if (outcome.kind === "ok") void outcome.response.body?.cancel().catch(() => void 0);
            controller.abort();
            return;
          }
          accelerateOutcome = outcome;
          if (outcome.kind === "ok") {
            primaryAbort.abort();
            finishResolve({ outcome, controller, viaAccelerate: true });
            return;
          }
          maybeFinishAfterBoth();
        }, (error) => {
          if (signal?.aborted) finishReject(error);
          else {
            accelerateOutcome = { kind: "unreachable" };
            maybeFinishAfterBoth();
          }
        });
      };
      hedgeTimer = setTimeout(startAccelerate, hedgeDelayMs);
      void this.fetchDirectReadHeaders(primary, range2, primaryAbort.signal, timeoutMs, {
        awaitFirstChunk: true,
        callerSignal: signal
      }).then(({ outcome, controller }) => {
        if (settled) {
          if (outcome.kind === "ok") void outcome.response.body?.cancel().catch(() => void 0);
          controller.abort();
          return;
        }
        primaryOutcome = outcome;
        if (outcome.kind === "ok") {
          accelerateAbort.abort();
          finishResolve({ outcome, controller, viaAccelerate: false });
          return;
        }
        if ((outcome.kind === "refused" || outcome.kind === "httpError" && !isRetryableDirectStatus(outcome.status)) && !accelerateStarted) {
          finishResolve({ outcome, viaAccelerate: false });
          return;
        }
        if (!accelerateStarted) startAccelerate();
        else maybeFinishAfterBoth();
      }, (error) => {
        if (signal?.aborted) finishReject(error);
        else {
          primaryOutcome = { kind: "unreachable" };
          if (!accelerateStarted) startAccelerate();
          else maybeFinishAfterBoth();
        }
      });
    });
  }
  async withMediaResponse(id, range2, consume, signal) {
    this.syncRouteGeneration();
    const refused = /* @__PURE__ */ Symbol("refused");
    const headerTimeoutMs = this.options.directReadHeaderTimeoutMs ?? DIRECT_READ_HEADER_TIMEOUT_MS;
    const consumeTarget = async (target) => {
      const fetched = await this.fetchDirectReadHeaders(target, range2, signal, headerTimeoutMs, { awaitFirstChunk: true, callerSignal: signal });
      if (fetched.outcome.kind === "refused") return refused;
      if (fetched.outcome.kind === "unreachable") return STORAGE_UNREACHABLE;
      if (fetched.outcome.kind === "httpError") throw new PortableAgentNetClientError(fetched.outcome.status, "MEDIA_STORAGE_READ_FAILED");
      return this.consumeDirectRead(fetched.outcome.response, fetched.controller, consume, signal);
    };
    const fromGrant = async (grant) => {
      if (!grant.accelerate) {
        const { outcome, controller } = await this.fetchDirectReadHeaders(grant.request, range2, signal, headerTimeoutMs);
        if (outcome.kind === "refused") return refused;
        if (outcome.kind === "unreachable") return STORAGE_UNREACHABLE;
        if (outcome.kind === "httpError") throw new PortableAgentNetClientError(outcome.status, "MEDIA_STORAGE_READ_FAILED");
        this.mediaRoute.notePrimaryHealthy();
        return (await this.consumeDirectRead(outcome.response, controller, consume, signal)).value;
      }
      if (this.mediaRoute.prefersAccelerate(grant.preferAccelerate)) {
        const first = await this.fetchDirectReadHeaders(grant.accelerate, range2, signal, headerTimeoutMs, { awaitFirstChunk: true, callerSignal: signal });
        if (first.outcome.kind === "ok") {
          try {
            const consumed = await this.consumeDirectRead(first.outcome.response, first.controller, consume, signal);
            this.mediaRoute.noteAccelerateHealthy();
            return consumed.value;
          } catch (error) {
            if (signal?.aborted || isNonRetryableReadError(error)) throw error;
          }
        }
        this.mediaRoute.clearAccelerate();
        const fallback = await consumeTarget(grant.request);
        if (fallback === refused || fallback === STORAGE_UNREACHABLE) return fallback;
        this.mediaRoute.notePrimaryHealthy();
        return fallback.value;
      }
      const raced = await this.hedgedDirectReadHeaders(grant.request, grant.accelerate, range2, signal, headerTimeoutMs);
      if (raced.outcome.kind === "refused") return refused;
      if (raced.outcome.kind === "unreachable") return STORAGE_UNREACHABLE;
      if (raced.outcome.kind === "httpError") throw new PortableAgentNetClientError(raced.outcome.status, "MEDIA_STORAGE_READ_FAILED");
      if (raced.viaAccelerate) {
        try {
          const consumed = await this.consumeDirectRead(raced.outcome.response, raced.controller, consume, signal);
          this.mediaRoute.preferAccelerate();
          return consumed.value;
        } catch (error) {
          if (signal?.aborted || isNonRetryableReadError(error)) throw error;
          this.mediaRoute.clearAccelerate();
          const fallback = await consumeTarget(grant.request);
          if (fallback === refused || fallback === STORAGE_UNREACHABLE) return fallback;
          this.mediaRoute.notePrimaryHealthy();
          return fallback.value;
        }
      }
      try {
        const consumed = await this.consumeDirectRead(raced.outcome.response, raced.controller, consume, signal);
        if (consumed.bytes > 0 && isSlowDirectUpload(consumed.bytes, consumed.elapsedMs)) {
          this.mediaRoute.notePrimarySlow();
        } else {
          this.mediaRoute.notePrimaryHealthy();
        }
        return consumed.value;
      } catch (error) {
        if (signal?.aborted || isNonRetryableReadError(error)) throw error;
        const retried = await consumeTarget(grant.accelerate);
        if (retried === refused || retried === STORAGE_UNREACHABLE) throw error;
        this.mediaRoute.preferAccelerate();
        return retried.value;
      }
    };
    const cached = this.directReachable() ? this.directReads.get(id) : void 0;
    if (cached && cached.until > this.nowMs()) {
      const result2 = await fromGrant(cached.grant);
      if (result2 !== refused && result2 !== STORAGE_UNREACHABLE) return result2;
      if (result2 === STORAGE_UNREACHABLE) this.directUnreachable();
      else this.directReads.delete(id);
    }
    const direct = this.directReachable();
    const granted = await this.mediaRequest("GET", "/media/" + encodeURIComponent(id), async (response, onByteProgress) => {
      if (response.headers.get(MEDIA_TRANSFER_HEADER) !== MEDIA_TRANSFER_DIRECT) return { relayed: await consume(response, onByteProgress) };
      return { grant: this.directGrant(await response.json()) };
    }, void 0, range2, signal, direct ? { [MEDIA_TRANSFER_HEADER]: MEDIA_TRANSFER_DIRECT } : {});
    if ("relayed" in granted) return granted.relayed;
    const minExpiry = granted.grant.accelerate ? Math.min(granted.grant.request.expiresAt, granted.grant.accelerate.expiresAt) : granted.grant.request.expiresAt;
    if (this.directReads.size >= 64) this.directReads.delete(this.directReads.keys().next().value);
    this.directReads.set(id, { grant: granted.grant, until: Math.min(minExpiry - 3e4, this.nowMs() + 10 * 6e4) });
    const result = await fromGrant(granted.grant);
    if (result === STORAGE_UNREACHABLE) {
      this.directUnreachable();
      return this.withMediaResponse(id, range2, consume, signal);
    }
    if (result === refused) throw new PortableAgentNetClientError(403, "MEDIA_STORAGE_READ_FAILED");
    return result;
  }
  async connect(options = {}) {
    return this.connectWithClockRetry(options, false);
  }
  async probeClockOffsetFromInfo(signedOffset) {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 3e3);
    try {
      const response = await (this.options.fetch ?? fetch)(this.base + "/api/agent-net/info", {
        method: "GET",
        redirect: "error",
        signal: controller.signal
      });
      this.options.assertCurrent();
      await response.body?.cancel().catch(() => void 0);
      return this.syncClockOffset(response, signedOffset);
    } catch {
      this.options.assertCurrent();
      return this.clockOffsets.hasDiverged(this.base, signedOffset);
    } finally {
      clearTimeout(timer);
      controller.abort();
    }
  }
  async connectWithClockRetry(options, retriedClockSkew) {
    const path = this.path("/ws"), signedOffset = this.clockOffsetMs(), header = await this.header("GET", path);
    this.options.assertCurrent();
    const url = this.base.replace(/^http/, "ws") + path, askUdp = this.options.relayUdpEnabled?.() === true && udpCredentialsAllowed(url);
    const ws = this.options.createWebSocket(url, {
      authorization: header,
      ...askUdp ? { [UDP_RELAY_HEADER]: UDP_RELAY_VERSION } : {},
      ...options.instance ? { [INSTANCE_HEADER]: options.instance } : {}
    });
    ws.binaryType = "arraybuffer";
    const timeoutMs = this.handshakeTimeoutStreak >= SLOW_HANDSHAKE_AFTER_TIMEOUTS ? SLOW_HANDSHAKE_TIMEOUT_MS : HANDSHAKE_TIMEOUT_MS;
    try {
      const uplink = await PortableUplink.open(ws, this, askUdp, timeoutMs);
      this.handshakeTimeoutStreak = 0;
      return uplink;
    } catch (error) {
      if (error instanceof Error && error.message === "AGENT_NET_HANDSHAKE_TIMEOUT") {
        this.handshakeTimeoutStreak += 1;
      } else {
        this.handshakeTimeoutStreak = 0;
      }
      if (!retriedClockSkew && error instanceof Error && error.message === "AGENT_NET_UPGRADE_401") {
        this.options.assertCurrent();
        let clockAdjusted = this.clockOffsets.hasDiverged(this.base, signedOffset);
        if (!clockAdjusted) {
          clockAdjusted = await this.probeClockOffsetFromInfo(signedOffset);
        }
        if (clockAdjusted) {
          this.options.assertCurrent();
          return this.connectWithClockRetry(options, true);
        }
      }
      throw error;
    }
  }
};
function bufferedBytes(ws) {
  return typeof ws.bufferedAmount === "number" && Number.isFinite(ws.bufferedAmount) && ws.bufferedAmount > 0 ? ws.bufferedAmount : 0;
}
var RELAY_PROBE_TIMEOUT_MS = 15e3;
var RELAY_KEEPALIVE_INTERVAL_MS = 25e3;
var PortableUplink = class _PortableUplink extends SocketEvents {
  constructor(ws) {
    super();
    __publicField(this, "ws", ws);
    __publicField(this, "kind", "agent-net");
    __publicField(this, "devices", []);
    __publicField(this, "delegations", []);
    __publicField(this, "delegationRequests", []);
    __publicField(this, "notifications", false);
    __publicField(this, "reconnectRequested", false);
    __publicField(this, "relayRttMs", null);
    __publicField(this, "supportsRelayProbe", false);
    __publicField(this, "controllerProbe");
    __publicField(this, "earlyProbeTimer");
    __publicField(this, "probeTimer", null);
    __publicField(this, "keepaliveTimer", null);
    __publicField(this, "lastProbeAt", -Infinity);
    __publicField(this, "lastInboundAt", -Infinity);
    __publicField(this, "relayConnectMs", null);
    __publicField(this, "udp", null);
    __publicField(this, "receiver", null);
    __publicField(this, "pending", []);
    __publicField(this, "pendingBytes", 0);
    __publicField(this, "datagramGuard");
    __publicField(this, "queues", /* @__PURE__ */ new Map());
    __publicField(this, "queuedBytes", 0);
    __publicField(this, "scheduled", null);
    __publicField(this, "stallSince", null);
    __publicField(this, "deadTimer", null);
    __publicField(this, "closed", false);
    __publicField(this, "closeEmitted", false);
  }
  relayProbeAgeMs() {
    return this.probeTimer === null ? null : performance.now() - this.lastProbeAt;
  }
  probeRelay(controller) {
    const now2 = performance.now();
    if (!this.supportsRelayProbe || this.closed || this.probeTimer || now2 - this.lastProbeAt < RELAY_PROBE_TIMEOUT_MS) return;
    const timeoutMs = relayProbeTimeoutMs(RELAY_PROBE_TIMEOUT_MS, this.relayRttMs, this.relayConnectMs);
    this.lastProbeAt = now2;
    this.controllerProbe = controller;
    const expire = () => {
      if (performance.now() - now2 > 2 * timeoutMs) {
        this.clearProbe();
        return;
      }
      this.controllerProbe = void 0;
      this.clearProbe();
      controller?.onResult("timeout");
      this.close();
      this.emitClose(1006);
    };
    this.probeTimer = setTimeout(expire, timeoutMs);
    this.probeTimer.unref?.();
    if (controller) {
      const earlyMs = relayProbeTimeoutMs(Math.max(3e3, 4 * (controller.rttMs ?? 0)), this.relayRttMs, this.relayConnectMs);
      if (earlyMs < timeoutMs) {
        this.earlyProbeTimer = setTimeout(() => {
          if (performance.now() - now2 <= 2 * earlyMs && controller.allowRecovery()) expire();
        }, earlyMs);
        this.earlyProbeTimer.unref?.();
      }
    }
    try {
      this.ws.send('{"type":"relay-probe"}');
    } catch {
      this.close();
      this.emitClose(1006);
      return;
    }
    controller?.onResult("started");
  }
  clearProbe(answered = false) {
    clearTimeout(this.earlyProbeTimer);
    this.earlyProbeTimer = void 0;
    const controller = this.controllerProbe;
    this.controllerProbe = void 0;
    if (controller && !answered) this.lastProbeAt = -Infinity;
    controller?.onResult(answered ? "answered" : "kept");
    if (this.probeTimer !== null) clearTimeout(this.probeTimer);
    this.probeTimer = null;
  }
  startKeepalive() {
    if (this.keepaliveTimer !== null || this.closed || !this.supportsRelayProbe) return;
    this.keepaliveTimer = setInterval(() => {
      if (this.closed) {
        this.clearKeepalive();
        return;
      }
      if (this.probeTimer !== null) return;
      if (performance.now() - this.lastInboundAt < RELAY_KEEPALIVE_INTERVAL_MS) return;
      this.probeRelay();
    }, RELAY_KEEPALIVE_INTERVAL_MS);
    this.keepaliveTimer.unref?.();
  }
  clearKeepalive() {
    if (this.keepaliveTimer !== null) clearInterval(this.keepaliveTimer);
    this.keepaliveTimer = null;
  }
  setDatagramGuard(guard) {
    this.datagramGuard = guard;
  }
  emitClose(code) {
    if (this.closeEmitted) return;
    this.closeEmitted = true;
    this.emit("close", code);
  }
  clearStall() {
    this.stallSince = null;
    if (this.deadTimer) {
      clearTimeout(this.deadTimer);
      this.deadTimer = null;
    }
  }
  armDeadCheck() {
    if (this.deadTimer || this.closed) return;
    this.deadTimer = setTimeout(() => {
      this.deadTimer = null;
      if (this.closed || this.stallSince === null) return;
      if (bufferedBytes(this.ws) === 0) {
        this.stallSince = null;
        return;
      }
      const elapsed = performance.now() - this.stallSince;
      if (elapsed >= RELAY_SEND_DEAD_MS) {
        this.close();
        this.emitClose(1006);
        return;
      }
      this.armDeadCheck();
    }, Math.max(50, RELAY_SEND_DEAD_MS - (this.stallSince === null ? 0 : performance.now() - this.stallSince)));
  }
  static open(ws, client, askUdp = false, handshakeTimeoutMs = HANDSHAKE_TIMEOUT_MS) {
    const uplink = new _PortableUplink(ws);
    const openedAt = performance.now();
    return new Promise((resolve, reject) => {
      let established = false, receivedHello = false;
      const timer = setTimeout(() => fail(new Error("AGENT_NET_HANDSHAKE_TIMEOUT")), handshakeTimeoutMs);
      const fail = (error) => {
        clearTimeout(timer);
        if (!established) reject(error);
        uplink.close();
        if (established) queueMicrotask(() => uplink.emitClose(1006));
      };
      let chain = Promise.resolve(), waiting = 0;
      ws.onerror = (event) => {
        const status = typeof event.message === "string" ? /\b(401|403)\b/.exec(event.message)?.[1] : void 0;
        fail(new Error(status ? "AGENT_NET_UPGRADE_" + status : "AGENT_NET_SOCKET_ERROR"));
      };
      ws.onclose = (event) => {
        clearTimeout(timer);
        if (!established) reject(new Error("AGENT_NET_CLOSED_" + event.code));
        uplink.clearProbe();
        uplink.clearKeepalive();
        uplink.closed = true;
        uplink.clearStall();
        if (established) uplink.emitClose(event.code);
      };
      ws.onmessage = (event) => {
        if (uplink.closed) return;
        if (bufferedBytes(ws) === 0) uplink.clearStall();
        if (++waiting > 512) {
          fail(new Error("AGENT_NET_RECEIVE_BACKPRESSURE"));
          return;
        }
        const receive = async () => {
          if (uplink.closed) return;
          client.options.assertCurrent();
          if (typeof event.data === "string") {
            if (utf8(event.data).length > MAX_CONTROL_BYTES) throw new Error("INVALID_CONTROL");
            const message = JSON.parse(event.data);
            if (message.type === "relay-pong" && receivedHello && uplink.supportsRelayProbe) {
              const now2 = performance.now();
              uplink.lastInboundAt = now2;
              if (uplink.probeTimer !== null) {
                uplink.relayRttMs = Math.max(0, Math.round(now2 - uplink.lastProbeAt));
              }
              uplink.clearProbe(true);
              return;
            }
            if (message.type === RECONNECT_NOTICE && receivedHello) {
              uplink.lastInboundAt = performance.now();
              uplink.reconnectRequested = true;
              uplink.emit("reconnect");
              return;
            }
            const requests = message.delegationRequests ?? [];
            if (!["hello", "directory"].includes(message.type) || !Array.isArray(message.devices) || !Array.isArray(message.delegations) || !Array.isArray(requests) || !client.trustedDirectory(message.devices, message.delegations, requests)) throw new Error("UNTRUSTED_DIRECTORY");
            uplink.devices = message.devices;
            uplink.delegations = message.delegations;
            uplink.delegationRequests = requests;
            if (message.type === "hello") {
              if (receivedHello || message.protocolVersion !== 2 || message.deviceId !== (client.delegation ? "guest:" + client.delegation.id : client.identity.deviceId)) throw new Error("INVALID_HELLO");
              uplink.supportsRelayProbe = !client.delegation && message.relayProbe === true;
              uplink.notifications = message.notifications === true;
              uplink.udp = askUdp ? udpCredentials(message.udp) : null;
              uplink.lastInboundAt = performance.now();
              uplink.relayConnectMs = uplink.lastInboundAt - openedAt;
              if (uplink.supportsRelayProbe) uplink.startKeepalive();
              receivedHello = true;
              established = true;
              clearTimeout(timer);
              resolve(uplink);
            } else {
              if (!receivedHello) throw new Error("INVALID_HELLO");
              uplink.lastInboundAt = performance.now();
              if (uplink.controllerProbe) uplink.clearProbe();
              uplink.emit("directory");
            }
            return;
          }
          if (!receivedHello) throw new Error("INVALID_HELLO");
          let bytes;
          if (event.data instanceof ArrayBuffer) bytes = new Uint8Array(event.data);
          else if (ArrayBuffer.isView(event.data)) bytes = new Uint8Array(event.data.buffer, event.data.byteOffset, event.data.byteLength);
          else throw new Error("INVALID_DATAGRAM_FRAME");
          const frame = decodeDatagrams(bytes);
          if (!frame) throw new Error("INVALID_DATAGRAM_FRAME");
          uplink.lastInboundAt = performance.now();
          if (uplink.controllerProbe) uplink.clearProbe();
          for (const packet of frame.datagrams) {
            if (uplink.receiver) uplink.receiver(frame.deviceId, packet);
            else {
              if (uplink.pending.length >= 512 || uplink.pendingBytes + packet.length > 1024 * 1024) throw new Error("AGENT_NET_RECEIVE_BACKPRESSURE");
              uplink.pending.push([frame.deviceId, packet.slice()]);
              uplink.pendingBytes += packet.length;
            }
          }
        };
        chain = chain.then(receive).catch((error) => fail(error instanceof Error ? error : new Error("INVALID_CONTROL"))).finally(() => {
          waiting--;
        });
      };
    });
  }
  onDatagram(receiver) {
    this.receiver = receiver;
    for (const [id, data] of this.pending) receiver(id, data);
    this.pending = [];
    this.pendingBytes = 0;
  }
  send(deviceId, data) {
    if (this.closed || this.ws.readyState !== 1 || !data.length || data.length > 65e3 || this.queuedBytes + data.length > 1024 * 1024 || this.queues.size >= 256) return;
    const packets = this.queues.get(deviceId) ?? [];
    packets.push(data.slice());
    this.queues.set(deviceId, packets);
    this.queuedBytes += data.length;
    if (this.scheduled) return;
    this.scheduled = setTimeout(() => {
      this.scheduled = null;
      const queues = this.queues;
      this.queues = /* @__PURE__ */ new Map();
      this.queuedBytes = 0;
      for (const [id, packets2] of queues) {
        let batch = [], size = 2 + id.length;
        const flush = () => {
          if (batch.length && !this.closed && this.ws.readyState === 1 && this.datagramGuard?.(id) !== false) {
            const bufferedBefore = bufferedBytes(this.ws);
            if (bufferedBefore === 0) this.clearStall();
            else if (this.stallSince === null) {
              this.stallSince = performance.now();
              this.armDeadCheck();
            } else if (performance.now() - this.stallSince >= RELAY_SEND_DEAD_MS) {
              this.close();
              this.emitClose(1006);
              return;
            }
            const stalled = this.stallSince !== null && performance.now() - this.stallSince >= RELAY_QUEUE_STALL_MS;
            if (!stalled && bufferedBefore <= 1024 * 1024) {
              try {
                this.ws.send(encodeDatagrams(id, batch));
                if (bufferedBytes(this.ws) > 0 && this.stallSince === null) {
                  this.stallSince = performance.now();
                  this.armDeadCheck();
                }
              } catch {
              }
            }
          }
          batch = [];
          size = 2 + id.length;
        };
        for (const packet of packets2) {
          if (size + 2 + packet.length > MAX_FRAME_BYTES2) flush();
          batch.push(packet);
          size += packet.length + 2;
        }
        flush();
      }
    }, 0);
  }
  presence(remoteControlEnabled, capabilities, metadata = {}) {
    if (!this.closed && this.ws.readyState === 1) this.ws.send(JSON.stringify({
      type: "presence",
      remoteControlEnabled,
      capabilities,
      platform: metadata.platform,
      app: metadata.app,
      appVersion: metadata.appVersion,
      busy: metadata.busy,
      deviceName: metadata.deviceName,
      ...typeof metadata.remoteDesktopEnabled === "boolean" ? { remoteDesktopEnabled: metadata.remoteDesktopEnabled } : {}
    }));
  }
  close() {
    this.clearProbe();
    this.clearKeepalive();
    if (this.closed) return;
    this.closed = true;
    this.clearStall();
    if (this.scheduled) clearTimeout(this.scheduled);
    this.scheduled = null;
    this.pending = [];
    this.pendingBytes = 0;
    this.queues.clear();
    this.queuedBytes = 0;
    this.ws.close();
  }
};

// ../../packages/agent-net/src/pathRouter.ts
var STANDBY_INITIAL_MEASURE_MS = 2e3;
var PATH_RTT_STALE_MS = 12e4;
var AUTO_RELAY_MIN_DELTA_MS = 25;
var AUTO_RELAY_MAX_DELTA_MS = 50;
var AUTO_RELAY_RATIO_MARGIN = 0.25;
var AUTO_DIRECT_RECOVER_DELTA_MS = 15;
var AUTO_SWITCH_COOLDOWN_MS = 3e4;
var AUTO_SWITCH_COOLDOWN_BACKOFF_MS = [3e4, 6e4, 12e4, 3e5];
var AUTO_SWITCH_STREAK_RESET_MS = 6e5;
var PEER_AUTO_RELAY_REEVALUATE_COOLDOWN_MS = 3e4;
var PEER_AUTO_RELAY_STALE_MS = 12e4;
var AUTO_EMERGENCY_RATIO = 2;
var AUTO_EMERGENCY_DELTA_MS = 100;
var AUTO_RELAY_RATIO = 1 + AUTO_RELAY_RATIO_MARGIN;
var PROBES_PER_ROUND = 4;
var REPROBE_BACKOFF_MULTIPLIERS = [1, 2, 4, 6];
var FALLBACK_REPROBE_MS = 1e3;
var FALLBACK_STREAK_RESET_MS = 6e4;
var AUTO_BUSY_BYTES_PER_SEC = 64 * 1024;
var AUTO_BUSY_WINDOW_MS = 5e3;
var ACTIVE_RTT_WINDOW_MS = 3e4;
var STANDBY_RTT_WINDOW_MS = 6e4;
var AUTO_CONFIRM_MS = 5e3;
var RETURN_TO_RELAY_WAITS_MS = [3e4, 6e4, 12e4, 3e5, 6e5];
var RETURN_TO_RELAY_RESET_MS = 12e4;
var RELAY_LEG_STABLE_MS = 3e4;
var DIRECT_STALL_RELAY_HOLD_BACKOFF_MS = [3e4, 6e4, 12e4, 3e5];
var DIRECT_STALL_STREAK_RESET_MS = 3e5;
var RTT_SAMPLE_MIN_GAP_MS = 1e3;
function autoRelaySwitchMarginMs(relayRttMs) {
  return Math.min(
    AUTO_RELAY_MAX_DELTA_MS,
    Math.max(AUTO_RELAY_MIN_DELTA_MS, relayRttMs * AUTO_RELAY_RATIO_MARGIN)
  );
}
function decideAutoPreferRelay(input) {
  const { currentPreferRelay, directRttMs, relayRttMs, msSinceLastSwitch } = input;
  const cooldownMs = input.cooldownMs ?? AUTO_SWITCH_COOLDOWN_MS;
  if (directRttMs === null || relayRttMs === null) return currentPreferRelay;
  if (!currentPreferRelay) {
    const severe2 = directRttMs >= relayRttMs * AUTO_EMERGENCY_RATIO && directRttMs - relayRttMs >= AUTO_EMERGENCY_DELTA_MS;
    if (!severe2 && msSinceLastSwitch < cooldownMs) return false;
    return directRttMs - relayRttMs >= autoRelaySwitchMarginMs(relayRttMs);
  }
  const severe = relayRttMs >= directRttMs * AUTO_EMERGENCY_RATIO && relayRttMs - directRttMs >= AUTO_EMERGENCY_DELTA_MS;
  if (!severe && msSinceLastSwitch < cooldownMs) return true;
  return !(directRttMs <= relayRttMs + AUTO_DIRECT_RECOVER_DELTA_MS);
}
function isPathPreference(value) {
  return value === "auto" || value === "direct" || value === "relay";
}
function parseIPv4(value) {
  const parts = value.trim().split(".");
  if (parts.length !== 4) return null;
  let result = 0n;
  for (const part of parts) {
    if (!/^\d{1,3}$/.test(part)) return null;
    const octet = Number(part);
    if (octet > 255) return null;
    result = result << 8n | BigInt(octet);
  }
  return result;
}
function parseIPv6(value) {
  let text2 = value.trim().toLowerCase();
  if (!text2.includes(":")) return null;
  const zone = text2.indexOf("%");
  if (zone >= 0) text2 = text2.slice(0, zone);
  if (text2.includes(".")) {
    const lastColon = text2.lastIndexOf(":");
    if (lastColon < 0) return null;
    const ipv4 = parseIPv4(text2.slice(lastColon + 1));
    if (ipv4 === null) return null;
    text2 = `${text2.slice(0, lastColon + 1)}${(ipv4 >> 16n & 0xffffn).toString(16)}:${(ipv4 & 0xffffn).toString(16)}`;
  }
  let groups;
  const double = text2.indexOf("::");
  if (double >= 0) {
    if (text2.indexOf("::", double + 2) >= 0) return null;
    const head = text2.slice(0, double);
    const tail = text2.slice(double + 2);
    const headParts = head ? head.split(":") : [];
    const tailParts = tail ? tail.split(":") : [];
    const missing = 8 - headParts.length - tailParts.length;
    if (missing < 0) return null;
    groups = [...headParts, ...Array.from({ length: missing }, () => "0"), ...tailParts];
  } else {
    groups = text2.split(":");
  }
  if (groups.length !== 8) return null;
  let result = 0n;
  for (const group of groups) {
    if (!/^[0-9a-f]{1,4}$/.test(group)) return null;
    result = result << 16n | BigInt(parseInt(group, 16));
  }
  return result;
}
function parsePrefix(value) {
  const trimmed = value.trim().replace(/^\//, "");
  if (!/^\d{1,3}$/.test(trimmed)) return null;
  return Number(trimmed);
}
function ipv4Mask(prefix3) {
  if (!Number.isInteger(prefix3) || prefix3 < 1 || prefix3 > 32) return null;
  return 0xffffffffn << BigInt(32 - prefix3) & 0xffffffffn;
}
function ipv6Mask(prefix3) {
  if (!Number.isInteger(prefix3) || prefix3 < 1 || prefix3 > 128) return null;
  return (1n << 128n) - 1n ^ (1n << BigInt(128 - prefix3)) - 1n;
}
function parseSubnetMask(raw, v6) {
  const trimmed = raw.trim();
  if (/^\/?\d{1,3}$/.test(trimmed)) {
    const prefix3 = Number(trimmed.replace("/", ""));
    return v6 ? ipv6Mask(prefix3) : ipv4Mask(prefix3);
  }
  const mask = v6 ? parseIPv6(trimmed) : parseIPv4(trimmed);
  return mask === null || mask === 0n ? null : mask;
}
function parseLocalSubnet(item) {
  if (!item || typeof item !== "object" || typeof item.address !== "string" || typeof item.netmask !== "string") return null;
  const interfaceName = typeof item.interfaceName === "string" ? item.interfaceName : "";
  if (interfaceName && isVirtualBridgeInterfaceName(interfaceName)) return null;
  const v6 = item.address.includes(":");
  const address = v6 ? parseIPv6(item.address) : parseIPv4(item.address);
  if (address === null) return null;
  const mask = parseSubnetMask(item.netmask, v6);
  if (mask === null) return null;
  return { address, mask, v6 };
}
function parseRoute(value) {
  if (typeof value !== "string") return null;
  const trimmed = value.trim();
  const slash = trimmed.lastIndexOf("/");
  const addressText = slash >= 0 ? trimmed.slice(0, slash) : trimmed;
  const v6 = addressText.includes(":");
  const address = v6 ? parseIPv6(addressText) : parseIPv4(addressText);
  if (address === null) return null;
  const prefix3 = slash >= 0 ? parsePrefix(trimmed.slice(slash + 1)) : v6 ? 128 : 32;
  if (prefix3 === null) return null;
  const mask = v6 ? ipv6Mask(prefix3) : ipv4Mask(prefix3);
  if (mask === null) return null;
  return { network: address & mask, mask, v6 };
}
function parseLocalNetwork(input) {
  if (!input) return null;
  const rawInterfaces = Array.isArray(input.interfaces) ? input.interfaces : [];
  const rawRoutes = Array.isArray(input.routes) ? input.routes : [];
  const checkRoute = typeof input.hasRoute === "function" ? input.hasRoute : void 0;
  const subnets = rawInterfaces.map(parseLocalSubnet).filter((item) => item !== null);
  const parsedRoutes = rawRoutes.map(parseRoute).filter((item) => item !== null);
  const providedNetworkInfo = rawRoutes.length > 0 || rawInterfaces.some((item) => typeof item === "object" && item !== null && item.netmask !== void 0);
  if (subnets.length === 0 && parsedRoutes.length === 0 && !checkRoute && !providedNetworkInfo) return null;
  return { subnets, routes: parsedRoutes, ...checkRoute ? { checkRoute } : {} };
}
function matchesSubnet(address, subnets) {
  const v6 = address.includes(":");
  const parsed = v6 ? parseIPv6(address) : parseIPv4(address);
  if (parsed === null) return false;
  return subnets.some((subnet) => subnet.v6 === v6 && (parsed & subnet.mask) === (subnet.address & subnet.mask));
}
var IPV4_HOST_MASK = 0xffffffffn;
var IPV6_HOST_MASK = (1n << 128n) - 1n;
var IPV4_CGNAT_NETWORK = 0x64400000n;
var IPV4_CGNAT_MASK = 0xffc00000n;
var IPV6_TAILSCALE_PREFIX = 0xfd7a115ca1e0n;
function isHostMask(mask, v6) {
  return mask === (v6 ? IPV6_HOST_MASK : IPV4_HOST_MASK);
}
function inExplicitVpnSpace(address, v6) {
  return v6 ? address >> 80n === IPV6_TAILSCALE_PREFIX : (address & IPV4_CGNAT_MASK) === IPV4_CGNAT_NETWORK;
}
function matchesVpnInterface(address, subnets) {
  if (!isVpnCandidate(address)) return false;
  const v6 = address.includes(":");
  const parsed = v6 ? parseIPv6(address) : parseIPv4(address);
  if (parsed === null) return false;
  return subnets.some(
    (subnet) => subnet.v6 === v6 && isHostMask(subnet.mask, v6) && inExplicitVpnSpace(subnet.address, v6) && inExplicitVpnSpace(parsed, v6)
  );
}
function hasReachableRoute(address, network) {
  if (matchesSubnet(address, network.subnets)) return true;
  if (matchesVpnInterface(address, network.subnets)) return true;
  if (network.routes.length > 0) {
    const v6 = address.includes(":");
    const parsed = v6 ? parseIPv6(address) : parseIPv4(address);
    if (parsed !== null && network.routes.some((route) => route.v6 === v6 && (parsed & route.mask) === route.network)) return true;
  }
  if (network.checkRoute) {
    try {
      if (network.checkRoute(address) === true) return true;
    } catch {
      return false;
    }
  }
  return false;
}
function prioritizeVpn(candidates, localNetwork) {
  const network = parseLocalNetwork(localNetwork);
  if (!network) return [...candidates].sort((a2, b) => Number(isVpnCandidate(b.address)) - Number(isVpnCandidate(a2.address)));
  const ranked = candidates.map((candidate, index) => {
    if (isVpnCandidate(candidate.address)) {
      return { candidate, index, tier: hasReachableRoute(candidate.address, network) ? 0 : 3 };
    }
    if (isPrivateCandidateAddress(candidate.address) && hasReachableRoute(candidate.address, network)) {
      return { candidate, index, tier: 1 };
    }
    return { candidate, index, tier: 2 };
  });
  ranked.sort((a2, b) => a2.tier - b.tier || a2.index - b.index);
  return ranked.map((item) => item.candidate);
}
var sameAddress = (a2, b) => a2 !== null && b !== null && a2.address === b.address && a2.port === b.port;
var candidateKey = (address) => `${address.address}#${address.port}`;
function sameCandidateOrder(a2, b) {
  if (a2.length !== b.length) return false;
  for (let i = 0; i < a2.length; i++) {
    if (!sameAddress(a2[i], b[i])) return false;
  }
  return true;
}
function pickNextCandidates(candidates, probed, limit, initial = []) {
  const targets = [...initial];
  const total = candidates.length;
  if (total === 0 || targets.length >= limit) return targets;
  const selected = new Set(targets.map(candidateKey));
  for (const key2 of selected) probed.add(key2);
  for (const candidate of candidates) {
    if (targets.length >= limit) break;
    const key2 = candidateKey(candidate);
    if (probed.has(key2) || selected.has(key2)) continue;
    selected.add(key2);
    probed.add(key2);
    targets.push(candidate);
  }
  if (targets.length < limit && candidates.some((candidate) => !selected.has(candidateKey(candidate)))) {
    probed.clear();
    for (const candidate of candidates) {
      if (targets.length >= limit) break;
      const key2 = candidateKey(candidate);
      if (selected.has(key2)) continue;
      selected.add(key2);
      probed.add(key2);
      targets.push(candidate);
    }
  }
  return targets;
}
function isPeerRelayVia(value) {
  return value === "udp" || value === "websocket" || value === "webrtc";
}
var PathRouter = class {
  constructor(port, reprobeMs, now2 = () => performance.now(), random = () => Math.random(), localNetwork) {
    __publicField(this, "port", port);
    __publicField(this, "reprobeMs", reprobeMs);
    __publicField(this, "now", now2);
    __publicField(this, "random", random);
    __publicField(this, "localNetwork", localNetwork);
    __publicField(this, "candidates", []);
    __publicField(this, "probedCandidates", /* @__PURE__ */ new Set());
    __publicField(this, "lastDirectAddress", null);
    __publicField(this, "lastObservedPath", null);
    __publicField(this, "measuredDirectRttMs", null);
    __publicField(this, "measuredDirectAt", 0);
    __publicField(this, "measuredRelayRttMs", null);
    __publicField(this, "measuredRelayAt", 0);
    __publicField(this, "localPreference", "auto");
    __publicField(this, "peerPreference", "auto");
    __publicField(this, "autoPreferRelay", false);
    __publicField(this, "peerAutoPreferRelay", false);
    __publicField(this, "peerAutoPreferRelayAt", Number.NEGATIVE_INFINITY);
    __publicField(this, "peerReevaluateRequestedAt", Number.NEGATIVE_INFINITY);
    __publicField(this, "lastPeerReevaluateMeasureAt", Number.NEGATIVE_INFINITY);
    __publicField(this, "pendingPeerReleaseSince", null);
    __publicField(this, "lastAutoSwitchAt", Number.NEGATIVE_INFINITY);
    __publicField(this, "autoSwitchStreak", 0);
    __publicField(this, "announcedRelayVia", null);
    __publicField(this, "peerRelayVia", null);
    __publicField(this, "reprobe", null);
    __publicField(this, "reprobeStep", 0);
    __publicField(this, "lastRelayDegradeProbeAt", Number.NEGATIVE_INFINITY);
    __publicField(this, "running", false);
    __publicField(this, "reprobing", false);
    __publicField(this, "fallbackReprobe", null);
    __publicField(this, "fallbackStreak", 0);
    __publicField(this, "directSince", Number.NEGATIVE_INFINITY);
    __publicField(this, "pathChangePending", false);
    __publicField(this, "standbyMeasure", null);
    __publicField(this, "initialStandbyTimer", null);
    __publicField(this, "probeRoundsAttempted", 0);
    __publicField(this, "directProbeAnswered", false);
    __publicField(this, "relayReprobeTicks", 0);
    __publicField(this, "lastReportedBlocker", null);
    __publicField(this, "samples", { direct: [], relay: [] });
    __publicField(this, "trafficMark", null);
    __publicField(this, "busy", false);
    __publicField(this, "autoDecided", false);
    __publicField(this, "pendingAutoFlip", null);
    __publicField(this, "offRelaySince", null);
    __publicField(this, "onRelaySince", null);
    __publicField(this, "returnAttempts", 0);
    __publicField(this, "relayLegChangedAt", Number.NEGATIVE_INFINITY);
    __publicField(this, "relayUdpStableSince", Number.NEGATIVE_INFINITY);
    __publicField(this, "lastRelayDegradeAt", Number.NEGATIVE_INFINITY);
    __publicField(this, "directStallUntil", Number.NEGATIVE_INFINITY);
    __publicField(this, "directStallStreak", 0);
    __publicField(this, "lastDirectStallAt", Number.NEGATIVE_INFINITY);
  }
  resolveLocalNetwork(override) {
    if (override !== void 0) return override;
    const source = this.localNetwork;
    if (typeof source === "function") {
      try {
        return source();
      } catch {
        return void 0;
      }
    }
    return source;
  }
  start() {
    this.running = true;
    this.reprobeStep = 0;
    this.scheduleReprobe();
    const standbyMs = this.reprobeMs * 3;
    this.initialStandbyTimer = setTimeout(() => {
      this.initialStandbyTimer = null;
      this.measureStandbyPath();
    }, Math.min(STANDBY_INITIAL_MEASURE_MS, standbyMs));
    this.initialStandbyTimer.unref?.();
    this.standbyMeasure = setInterval(() => this.measureStandbyPath(), standbyMs);
    this.standbyMeasure.unref?.();
  }
  stop() {
    this.running = false;
    if (this.reprobe) clearTimeout(this.reprobe);
    this.reprobe = null;
    if (this.standbyMeasure) clearInterval(this.standbyMeasure);
    this.standbyMeasure = null;
    if (this.initialStandbyTimer) clearTimeout(this.initialStandbyTimer);
    this.initialStandbyTimer = null;
    this.cancelFallbackReprobe();
  }
  observePath(active = this.port.path()) {
    if (active === null || active === this.lastObservedPath) return false;
    const previous = this.lastObservedPath;
    this.lastObservedPath = active;
    this.pathChangePending = true;
    const now2 = this.now();
    if (active === "direct") {
      this.cancelFallbackReprobe();
      this.directSince = now2;
      const addr = this.port.closed() ? null : this.port.directAddress();
      if (addr) this.lastDirectAddress = addr;
    } else if (previous === "direct") {
      this.scheduleFallbackReprobe(now2);
    }
    return true;
  }
  scheduleFallbackReprobe(now2) {
    if (!this.running || this.reprobing || this.port.closed() || this.effectivePreferRelay() || this.fallbackReprobe) return;
    if (now2 - this.directSince >= FALLBACK_STREAK_RESET_MS) this.fallbackStreak = 0;
    const delay = Math.min(this.reprobeMs, FALLBACK_REPROBE_MS * 2 ** Math.min(this.fallbackStreak, 16));
    this.fallbackStreak += 1;
    this.fallbackReprobe = setTimeout(() => {
      this.fallbackReprobe = null;
      if (!this.running || this.port.closed() || this.port.path() !== "relay" || this.effectivePreferRelay()) return;
      const targets = this.pickDirectTargets();
      if (targets.length === 0) return;
      const measureFirst = this.localPreference === "auto" && this.port.relayAddress() !== null;
      for (const target of targets) {
        if (measureFirst) this.port.measure(target);
        else this.port.probe(target);
      }
      this.scheduleReprobe();
    }, delay);
    this.fallbackReprobe.unref?.();
  }
  cancelFallbackReprobe() {
    if (this.fallbackReprobe) clearTimeout(this.fallbackReprobe);
    this.fallbackReprobe = null;
  }
  scheduleReprobe() {
    if (!this.running || this.port.closed()) return;
    if (this.reprobe) clearTimeout(this.reprobe);
    const multiplier = REPROBE_BACKOFF_MULTIPLIERS[Math.min(this.reprobeStep, REPROBE_BACKOFF_MULTIPLIERS.length - 1)];
    const baseDelay = this.reprobeMs * multiplier;
    const delay = this.reprobeStep > 0 ? Math.max(1, Math.round(baseDelay * (0.85 + this.random() * 0.3))) : baseDelay;
    this.reprobe = setTimeout(() => {
      this.reprobe = null;
      if (!this.running || this.port.closed()) return;
      this.reprobing = true;
      try {
        const now2 = this.now();
        if (now2 >= this.directStallUntil) this.clearDirectStallHold("switch");
        const probedOnDegrade = this.announceRelayVia();
        const autoSwitchedToDirect = this.localPreference === "auto" && this.evaluateAutoRoute(true) && !this.effectivePreferRelay();
        const current = this.port.path();
        this.observePath(current);
        if (current === "direct") {
          this.resetRelayDiagnostics();
          this.reprobeStep = 0;
        } else if (current === "relay" && !this.effectivePreferRelay() && !probedOnDegrade && !autoSwitchedToDirect && this.candidates.length > 0) {
          this.cancelFallbackReprobe();
          this.probeCandidates();
          this.reprobeStep = Math.min(this.reprobeStep + 1, REPROBE_BACKOFF_MULTIPLIERS.length - 1);
        }
        if (current === "relay") {
          this.port.onRelayReprobe?.();
          this.relayReprobeTicks += 1;
          this.maybeReportRelayBlocker();
        }
      } finally {
        this.reprobing = false;
      }
      this.keepOnPreferredRelay();
      this.scheduleReprobe();
    }, delay);
    this.reprobe.unref?.();
  }
  keepOnPreferredRelay() {
    const now2 = this.now();
    const current = this.port.path();
    if (!this.effectivePreferRelay() || current === null) {
      this.offRelaySince = null;
      this.onRelaySince = null;
      return;
    }
    if (current === "relay") {
      this.offRelaySince = null;
      this.onRelaySince ?? (this.onRelaySince = now2);
      if (now2 - this.onRelaySince >= RETURN_TO_RELAY_RESET_MS) this.returnAttempts = 0;
      return;
    }
    this.onRelaySince = null;
    if (this.offRelaySince === null) {
      this.offRelaySince = now2;
      return;
    }
    const wait = RETURN_TO_RELAY_WAITS_MS[Math.min(this.returnAttempts, RETURN_TO_RELAY_WAITS_MS.length - 1)];
    const offRelayMs = now2 - this.offRelaySince;
    if (offRelayMs < wait || now2 - this.relayLegChangedAt < RELAY_LEG_STABLE_MS) return;
    const relay = this.port.relayAddress();
    if (!relay) return;
    this.returnAttempts += 1;
    this.offRelaySince = now2;
    const { directRttMs, relayRttMs } = this.pathMetrics("passive");
    this.port.onRouteEvent?.({ kind: "return-to-relay", attempt: this.returnAttempts, offRelayMs, directRttMs, relayRttMs });
    this.port.probe(relay);
  }
  onRelayDegradedToWebSocket() {
    if (this.port.closed()) return false;
    const now2 = this.now();
    const stableUdp = this.relayUdpStableSince === Number.NEGATIVE_INFINITY || now2 - this.relayUdpStableSince >= RELAY_LEG_STABLE_MS;
    const repeatDegrade = now2 - this.lastRelayDegradeAt < AUTO_SWITCH_STREAK_RESET_MS;
    const recentAutoSwitch = now2 - this.lastAutoSwitchAt < AUTO_SWITCH_COOLDOWN_MS;
    this.lastRelayDegradeAt = now2;
    this.relayUdpStableSince = Number.NEGATIVE_INFINITY;
    this.reprobeStep = 0;
    if (stableUdp && !repeatDegrade && !recentAutoSwitch) {
      this.lastAutoSwitchAt = Number.NEGATIVE_INFINITY;
      this.autoSwitchStreak = 0;
    }
    if (this.running) this.scheduleReprobe();
    if (this.port.path() !== "relay") return false;
    if (now2 - this.lastRelayDegradeProbeAt < this.reprobeMs) return false;
    if (this.effectivePreferRelay()) {
      this.lastRelayDegradeProbeAt = now2;
      this.measureStandbyPath();
      return true;
    }
    if (this.candidates.length === 0) return false;
    this.lastRelayDegradeProbeAt = now2;
    this.probeCandidates();
    return true;
  }
  appendCandidates(candidates) {
    if (!candidates.length) return;
    this.candidates.push(...candidates);
  }
  setCandidates(candidates, localNetwork) {
    this.candidates = prioritizeVpn(candidates, this.resolveLocalNetwork(localNetwork));
    this.probedCandidates.clear();
    this.probeRoundsAttempted = 0;
    this.directProbeAnswered = false;
    if (candidates.length > 0 && this.lastReportedBlocker === "no-peer-candidates") {
      this.lastReportedBlocker = null;
    }
    this.reprobeStep = 0;
    if (this.running) this.scheduleReprobe();
    if (this.port.path() !== "direct" && this.lastDirectAddress && !this.candidates.some((c) => sameAddress(c, this.lastDirectAddress))) {
      this.lastDirectAddress = null;
    }
    if (this.effectivePreferRelay()) this.measureStandbyPath();
    else this.probeCandidates();
  }
  onPeerPreference(message) {
    const hasPref = isPathPreference(message.pathPreference);
    const hasAuto = typeof message.autoRelay === "boolean";
    const askReevaluate = message.reevaluateAuto === true;
    if (!hasPref && !hasAuto && !askReevaluate) return;
    const now2 = this.now();
    if (hasPref) {
      this.peerPreference = message.pathPreference;
      if (this.effectivePreferDirect()) this.clearDirectStallHold("none");
    }
    if (hasAuto) {
      this.peerAutoPreferRelay = message.autoRelay;
      this.peerAutoPreferRelayAt = this.peerAutoPreferRelay ? now2 : Number.NEGATIVE_INFINITY;
      this.pendingPeerReleaseSince = null;
    }
    if (hasPref || hasAuto) this.applyRoutePreference(true);
    if (askReevaluate && this.localPreference === "auto" && this.autoPreferRelay && now2 - this.lastPeerReevaluateMeasureAt >= this.reprobeMs) {
      this.lastPeerReevaluateMeasureAt = now2;
      this.measureStandbyPath();
    }
  }
  onPeerRelayVia(message) {
    if (!isPeerRelayVia(message.relayVia)) return;
    const previous = this.peerRelayVia;
    this.peerRelayVia = message.relayVia;
    const now2 = this.now();
    if (previous !== message.relayVia) {
      this.relayLegChangedAt = now2;
      if (message.relayVia === "udp") this.relayUdpStableSince = now2;
    }
    if (previous === "udp" && message.relayVia === "websocket") this.onRelayDegradedToWebSocket();
  }
  announceRelayVia() {
    if (this.port.closed()) return false;
    const via = this.port.localRelayVia?.() ?? null;
    if (via === null || via === this.announcedRelayVia) return false;
    const previous = this.announcedRelayVia;
    this.announcedRelayVia = via;
    const now2 = this.now();
    this.relayLegChangedAt = now2;
    if (via === "udp") this.relayUdpStableSince = now2;
    this.port.writeControl(`${JSON.stringify({ relayVia: via })}
`);
    if (previous === "udp" && via === "websocket") return this.onRelayDegradedToWebSocket();
    return false;
  }
  announcePathPreference(reevaluateAuto = false) {
    if (this.port.closed()) return;
    const payload = reevaluateAuto ? { pathPreference: this.localPreference, autoRelay: this.autoPreferRelay, reevaluateAuto: true } : { pathPreference: this.localPreference, autoRelay: this.autoPreferRelay };
    this.port.writeControl(`${JSON.stringify(payload)}
`);
  }
  effectivePreferRelay() {
    if (this.localPreference !== "auto") return this.localPreference === "relay";
    if (this.peerPreference !== "auto") return this.peerPreference === "relay";
    return this.now() < this.directStallUntil || this.autoPreferRelay || this.peerAutoPreferRelay;
  }
  onDirectStalled() {
    if (this.port.closed() || this.port.path() !== "direct") return false;
    if (this.effectivePreferDirect()) return false;
    const relay = this.port.relayAddress();
    if (!relay) return false;
    const now2 = this.now();
    if (now2 - this.lastDirectStallAt >= DIRECT_STALL_STREAK_RESET_MS || now2 - this.directSince >= DIRECT_STALL_STREAK_RESET_MS) {
      this.directStallStreak = 0;
    }
    const holdMs = DIRECT_STALL_RELAY_HOLD_BACKOFF_MS[Math.min(this.directStallStreak, DIRECT_STALL_RELAY_HOLD_BACKOFF_MS.length - 1)];
    this.directStallStreak = Math.min(this.directStallStreak + 1, DIRECT_STALL_RELAY_HOLD_BACKOFF_MS.length - 1);
    this.lastDirectStallAt = now2;
    this.directStallUntil = Math.max(this.directStallUntil, now2 + holdMs);
    this.cancelFallbackReprobe();
    this.reprobeStep = 0;
    if (this.running) this.scheduleReprobe();
    this.applyRoutePreference(false);
    this.port.probe(relay);
    return true;
  }
  clearDirectStallHold(apply2) {
    if (this.directStallUntil <= Number.NEGATIVE_INFINITY) return false;
    this.directStallUntil = Number.NEGATIVE_INFINITY;
    if (apply2 === "sync") this.applyRoutePreference(false);
    else if (apply2 === "switch") this.applyRoutePreference(true);
    return true;
  }
  effectivePreferDirect() {
    if (this.localPreference !== "auto") return this.localPreference === "direct";
    return this.peerPreference === "direct";
  }
  freshRtt(value, at2, now2) {
    return value !== null && now2 - at2 <= PATH_RTT_STALE_MS ? value : null;
  }
  observeTraffic(now2) {
    const bytes = this.port.wireBytes?.() ?? null;
    if (bytes === null || !Number.isFinite(bytes)) {
      this.trafficMark = null;
      this.busy = false;
      return;
    }
    const mark = this.trafficMark;
    if (!mark || bytes < mark.bytes || now2 < mark.at) {
      this.trafficMark = { at: now2, bytes };
      return;
    }
    const elapsed = now2 - mark.at;
    if (elapsed < AUTO_BUSY_WINDOW_MS) return;
    this.busy = (bytes - mark.bytes) * 1e3 / elapsed >= AUTO_BUSY_BYTES_PER_SEC;
    this.trafficMark = { at: now2, bytes };
  }
  recordSample(path, rttMs, now2, active, address) {
    const list = this.samples[path];
    const busy = active && this.busy;
    const last = list[list.length - 1];
    const sameTarget = last ? last.address === null ? address === null : sameAddress(last.address, address) : false;
    if (active && last?.active && sameTarget && now2 - last.at < RTT_SAMPLE_MIN_GAP_MS) {
      last.rttMs = Math.min(last.rttMs, rttMs);
      last.busy || (last.busy = busy);
    } else {
      list.push({ at: now2, rttMs, active, busy, address });
    }
    while (list.length > 0 && now2 - list[0].at > STANDBY_RTT_WINDOW_MS) list.shift();
  }
  bestIdleRtt(path, now2) {
    let best = null;
    for (const sample of this.samples[path]) {
      if (sample.busy || now2 - sample.at > (sample.active ? ACTIVE_RTT_WINDOW_MS : STANDBY_RTT_WINDOW_MS)) continue;
      if (path === "direct" && !sameAddress(sample.address, this.lastDirectAddress)) continue;
      if (best === null || sample.rttMs < best) best = sample.rttMs;
    }
    return best;
  }
  decisionRtts() {
    const metrics = this.pathMetrics();
    const now2 = this.now();
    const active = this.port.path();
    const pick = (path, shown) => this.bestIdleRtt(path, now2) ?? (path === active && this.busy ? null : shown);
    const directRttMs = pick("direct", metrics.directRttMs);
    const relayRttMs = pick("relay", metrics.relayRttMs);
    if (!this.busy && metrics.directRttMs !== null && metrics.relayRttMs !== null) {
      const current = decideAutoPreferRelay({
        currentPreferRelay: this.autoPreferRelay,
        directRttMs: metrics.directRttMs,
        relayRttMs: metrics.relayRttMs,
        msSinceLastSwitch: Infinity
      });
      if (current === this.autoPreferRelay) return metrics;
    }
    return { directRttMs, relayRttMs };
  }
  pathMetrics(mode) {
    const now2 = this.now();
    const active = this.port.path();
    const activeRtt = this.port.activeRttMs();
    if (mode !== "passive") this.observePath(active);
    const pathChanged = mode !== "passive" && active !== null && this.pathChangePending;
    if (pathChanged) this.pathChangePending = false;
    const activeDirectAddress = mode !== "passive" && active === "direct" && !this.port.closed() ? this.port.directAddress() : null;
    if (mode !== "passive" && active !== null) {
      this.observeTraffic(now2);
      if (activeRtt !== null) this.recordSample(active, activeRtt, now2, true, activeDirectAddress);
    }
    if (active === "direct") {
      if (mode !== "passive") {
        const addr = activeDirectAddress;
        if (addr) this.lastDirectAddress = addr;
        if (activeRtt !== null) {
          this.measuredDirectRttMs = activeRtt;
          this.measuredDirectAt = now2;
        }
      }
      const relayRttMs = this.freshRtt(this.measuredRelayRttMs, this.measuredRelayAt, now2);
      if (pathChanged && relayRttMs === null) this.measureStandbyPath();
      return {
        directRttMs: activeRtt ?? this.freshRtt(this.measuredDirectRttMs, this.measuredDirectAt, now2),
        relayRttMs,
        preference: this.localPreference,
        peerRelayVia: this.peerRelayVia
      };
    }
    if (active === "relay") {
      if (mode !== "passive" && activeRtt !== null) {
        this.measuredRelayRttMs = activeRtt;
        this.measuredRelayAt = now2;
      }
      const directRttMs = this.freshRtt(this.measuredDirectRttMs, this.measuredDirectAt, now2);
      if (pathChanged && this.effectivePreferRelay() && directRttMs === null) this.measureStandbyPath();
      return {
        directRttMs,
        relayRttMs: activeRtt ?? this.freshRtt(this.measuredRelayRttMs, this.measuredRelayAt, now2),
        preference: this.localPreference,
        peerRelayVia: this.peerRelayVia
      };
    }
    return {
      directRttMs: this.freshRtt(this.measuredDirectRttMs, this.measuredDirectAt, now2),
      relayRttMs: this.freshRtt(this.measuredRelayRttMs, this.measuredRelayAt, now2),
      preference: this.localPreference,
      peerRelayVia: this.peerRelayVia
    };
  }
  setPathPreference(preference) {
    if (this.port.closed()) return;
    this.localPreference = preference;
    this.lastAutoSwitchAt = Number.NEGATIVE_INFINITY;
    this.autoSwitchStreak = 0;
    this.pendingAutoFlip = null;
    this.pendingPeerReleaseSince = null;
    this.returnAttempts = 0;
    this.offRelaySince = null;
    this.directStallStreak = 0;
    this.lastDirectStallAt = Number.NEGATIVE_INFINITY;
    this.lastRelayDegradeAt = Number.NEGATIVE_INFINITY;
    this.clearDirectStallHold("none");
    if (preference !== "auto") {
      this.autoPreferRelay = false;
    } else {
      this.evaluateAutoRoute(false, true);
    }
    this.announcePathPreference();
    this.applyRoutePreference(true);
  }
  rerankCandidates() {
    if (this.port.closed() || this.candidates.length === 0) return;
    const reranked = prioritizeVpn(this.candidates, this.resolveLocalNetwork());
    if (sameCandidateOrder(this.candidates, reranked)) return;
    this.candidates = reranked;
  }
  onLocalNetworkChanged() {
    if (this.port.closed()) return;
    this.lastAutoSwitchAt = Number.NEGATIVE_INFINITY;
    this.autoSwitchStreak = 0;
    this.measuredDirectRttMs = null;
    this.measuredDirectAt = 0;
    this.samples.direct = [];
    this.measuredRelayRttMs = null;
    this.measuredRelayAt = 0;
    this.samples.relay = [];
    this.trafficMark = null;
    this.busy = false;
    this.autoDecided = false;
    this.pendingAutoFlip = null;
    this.pendingPeerReleaseSince = null;
    this.returnAttempts = 0;
    this.offRelaySince = null;
    const keepDirectStallHold = this.port.path() === "direct" && this.now() < this.directStallUntil && this.effectivePreferRelay();
    if (!keepDirectStallHold) {
      this.directStallStreak = 0;
      this.lastDirectStallAt = Number.NEGATIVE_INFINITY;
      this.clearDirectStallHold("sync");
    }
    this.lastRelayDegradeAt = Number.NEGATIVE_INFINITY;
    this.candidates = prioritizeVpn(this.candidates, this.resolveLocalNetwork());
    this.probedCandidates.clear();
    this.resetRelayDiagnostics();
    this.reprobeStep = 0;
    this.cancelFallbackReprobe();
    this.fallbackStreak = 0;
    if (this.running) this.scheduleReprobe();
    if (keepDirectStallHold) {
      const relay = this.port.relayAddress();
      if (relay) this.port.probe(relay);
    } else if (this.port.path() === "relay") {
      if (this.effectivePreferRelay()) this.measureStandbyPath();
      else this.probeCandidates();
    }
  }
  onProbeRtt(address, relay, rttUs) {
    if (this.port.closed()) return;
    const now2 = this.now();
    const rttMs = Math.max(0.1, rttUs / 1e3);
    this.recordSample(relay ? "relay" : "direct", rttMs, now2, false, relay ? null : address);
    if (relay) {
      this.measuredRelayRttMs = rttMs;
      this.measuredRelayAt = now2;
    } else {
      this.directProbeAnswered = true;
      const direct = address;
      const existingFresh = this.freshRtt(this.measuredDirectRttMs, this.measuredDirectAt, now2);
      const keepExisting = this.lastDirectAddress !== null && !sameAddress(this.lastDirectAddress, direct) && existingFresh !== null && now2 - this.measuredDirectAt < this.reprobeMs && existingFresh < rttMs;
      if (!keepExisting) {
        this.lastDirectAddress = direct;
        this.measuredDirectRttMs = rttMs;
        this.measuredDirectAt = now2;
      }
    }
    const autoChanged = this.evaluateAutoRoute(true);
    if (!autoChanged && !relay && this.port.path() === "relay" && !this.effectivePreferRelay() && this.pendingAutoFlip?.preferRelay !== true) {
      this.port.probe(this.lastDirectAddress ?? address);
    }
  }
  evaluateAutoRoute(applyAndNotify, immediate = false) {
    if (this.localPreference !== "auto") return false;
    const { directRttMs, relayRttMs } = this.decisionRtts();
    const now2 = this.now();
    const cooldownMs = AUTO_SWITCH_COOLDOWN_BACKOFF_MS[Math.min(this.autoSwitchStreak, AUTO_SWITCH_COOLDOWN_BACKOFF_MS.length - 1)];
    const next = decideAutoPreferRelay({
      currentPreferRelay: this.autoPreferRelay,
      directRttMs,
      relayRttMs,
      msSinceLastSwitch: now2 - this.lastAutoSwitchAt,
      cooldownMs
    });
    if (next === this.autoPreferRelay) {
      this.pendingAutoFlip = null;
      if (directRttMs !== null && relayRttMs !== null) this.autoDecided = true;
      return this.maybeReevaluatePeerAutoRelay(applyAndNotify, now2, directRttMs, relayRttMs);
    }
    this.pendingPeerReleaseSince = null;
    if (this.busy && this.autoDecided && !immediate) {
      this.pendingAutoFlip = null;
      return false;
    }
    if (this.autoDecided && !immediate) {
      const pending = this.pendingAutoFlip;
      if (pending?.preferRelay !== next) {
        this.pendingAutoFlip = { preferRelay: next, since: now2 };
        return false;
      }
      if (now2 - pending.since < AUTO_CONFIRM_MS) return false;
    }
    this.pendingAutoFlip = null;
    this.autoDecided = true;
    this.autoPreferRelay = next;
    if (now2 - this.lastAutoSwitchAt >= AUTO_SWITCH_STREAK_RESET_MS) this.autoSwitchStreak = 0;
    else this.autoSwitchStreak = Math.min(this.autoSwitchStreak + 1, AUTO_SWITCH_COOLDOWN_BACKOFF_MS.length - 1);
    this.lastAutoSwitchAt = now2;
    this.port.onRouteEvent?.({ kind: "auto-switch", to: next ? "relay" : "direct", directRttMs, relayRttMs });
    if (applyAndNotify) {
      this.announcePathPreference();
      this.applyRoutePreference(true);
    }
    return true;
  }
  maybeReevaluatePeerAutoRelay(applyAndNotify, now2, directRttMs, relayRttMs) {
    if (!applyAndNotify || this.autoPreferRelay || !this.peerAutoPreferRelay || this.peerPreference !== "auto" || this.busy || now2 < this.directStallUntil || directRttMs === null || relayRttMs === null) {
      this.pendingPeerReleaseSince = null;
      return false;
    }
    const directClearlyFaster = relayRttMs - directRttMs >= autoRelaySwitchMarginMs(directRttMs);
    if (!directClearlyFaster) {
      this.pendingPeerReleaseSince = null;
      return false;
    }
    if (now2 - this.peerReevaluateRequestedAt >= PEER_AUTO_RELAY_REEVALUATE_COOLDOWN_MS) {
      this.peerReevaluateRequestedAt = now2;
      this.announcePathPreference(true);
    }
    if (now2 - this.peerAutoPreferRelayAt < PEER_AUTO_RELAY_STALE_MS) {
      this.pendingPeerReleaseSince = null;
      return false;
    }
    if (this.pendingPeerReleaseSince === null) {
      this.pendingPeerReleaseSince = now2;
      return false;
    }
    if (now2 - this.pendingPeerReleaseSince < AUTO_CONFIRM_MS) return false;
    this.pendingPeerReleaseSince = null;
    this.peerAutoPreferRelay = false;
    this.peerAutoPreferRelayAt = Number.NEGATIVE_INFINITY;
    this.announcePathPreference(true);
    this.applyRoutePreference(true);
    return true;
  }
  pickDirectTargets() {
    const now2 = this.now();
    if (this.lastDirectAddress && this.freshRtt(this.measuredDirectRttMs, this.measuredDirectAt, now2) === null) {
      this.lastDirectAddress = null;
    }
    const initial = this.lastDirectAddress ? [this.lastDirectAddress] : [];
    return pickNextCandidates(this.candidates, this.probedCandidates, PROBES_PER_ROUND, initial);
  }
  applyRoutePreference(triggerSwitch) {
    if (this.port.closed()) return;
    const preferRelay = this.effectivePreferRelay();
    this.port.setPreferRelay(preferRelay);
    if (!triggerSwitch) return;
    const current = this.port.path();
    if (preferRelay && current === "direct") {
      const relay = this.port.relayAddress();
      if (relay) this.port.probe(relay);
      this.reportRelayBlocker(this.relayPreferenceReason());
    } else if (preferRelay && current === "relay") {
      this.reportRelayBlocker(this.relayPreferenceReason());
    } else if (!preferRelay && current === "relay") {
      for (const target of this.pickDirectTargets()) this.port.probe(target);
    }
  }
  relayPreferenceReason() {
    if (this.localPreference === "relay" || this.localPreference === "auto" && this.peerPreference === "relay") {
      return "manual-prefer-relay";
    }
    return "auto-prefer-relay";
  }
  resetRelayDiagnostics() {
    this.probeRoundsAttempted = 0;
    this.directProbeAnswered = false;
    this.relayReprobeTicks = 0;
    this.lastReportedBlocker = null;
  }
  reportRelayBlocker(reason) {
    if (!this.port.onRelayDiagnostics || this.port.closed() || this.lastReportedBlocker === reason) return;
    this.lastReportedBlocker = reason;
    let peerPublicCandidates = 0;
    let peerLocalCandidates = 0;
    for (const candidate of this.candidates) {
      if (isPrivateCandidateAddress(candidate.address)) peerLocalCandidates += 1;
      else peerPublicCandidates += 1;
    }
    const { directRttMs, relayRttMs } = this.pathMetrics();
    this.port.onRelayDiagnostics({
      reason,
      peerPublicCandidates,
      peerLocalCandidates,
      directRttMs,
      relayRttMs
    });
  }
  maybeReportRelayBlocker() {
    if (!this.port.onRelayDiagnostics || this.port.closed() || this.port.path() !== "relay") return;
    if (this.effectivePreferRelay()) {
      this.reportRelayBlocker(this.relayPreferenceReason());
      return;
    }
    if (this.relayReprobeTicks < 2) return;
    if (this.candidates.length === 0) {
      this.reportRelayBlocker("no-peer-candidates");
    } else if (this.probeRoundsAttempted >= 2 && !this.directProbeAnswered) {
      this.reportRelayBlocker("probes-unanswered");
    }
  }
  measureStandbyPath() {
    if (this.port.closed()) return;
    const current = this.port.path();
    if (current === "direct") {
      const relay = this.port.relayAddress();
      if (relay) this.port.measure(relay);
    } else if (current === "relay" && this.effectivePreferRelay()) {
      for (const target of this.pickDirectTargets()) this.port.measure(target);
    }
  }
  probeCandidates() {
    if (this.port.closed()) return;
    const targets = pickNextCandidates(this.candidates, this.probedCandidates, PROBES_PER_ROUND);
    if (targets.length > 0) this.probeRoundsAttempted += 1;
    const measureFirst = this.localPreference === "auto" && this.port.path() === "relay" && this.port.relayAddress() !== null;
    for (const target of targets) {
      if (measureFirst) this.port.measure(target);
      else this.port.probe(target);
    }
  }
};

// ../../packages/agent-net/src/candidates.ts
var BATCH_SIZE = 16;
var MAX_BATCHES = 8;
function normalizeCandidates(found, publicOnly) {
  const seen = /* @__PURE__ */ new Set();
  const rank = (item) => candidatePriorityRank(item.address, item.interfaceName);
  return found.filter((item) => item.address.length <= 128 && (!publicOnly || !isPrivateCandidateAddress(item.address))).sort((a2, b) => rank(a2) - rank(b)).filter(({ address, port }) => {
    const key2 = `${address}|${port}`;
    if (seen.has(key2)) return false;
    seen.add(key2);
    return true;
  }).slice(0, BATCH_SIZE * MAX_BATCHES).map(({ address, port }) => ({ address, port }));
}
var CandidateExchange = class {
  constructor() {
    __publicField(this, "pending", []);
    __publicField(this, "remaining", 0);
  }
  start(candidates) {
    const first = [];
    this.pending = [];
    const privateLimit = Math.max(2, candidates.length - BATCH_SIZE * (MAX_BATCHES - 1));
    let privateV6 = 0;
    for (const candidate of candidates) {
      const ula = candidate.address.includes(":") && isPrivateCandidateAddress(candidate.address);
      const inFirstRound = first.length < PROBES_PER_ROUND;
      if (inFirstRound || first.length < BATCH_SIZE && (!ula || privateV6 < privateLimit)) {
        first.push(candidate);
        if (ula) privateV6++;
      } else if (this.pending.length < BATCH_SIZE * (MAX_BATCHES - 1)) {
        this.pending.push(candidate);
      }
    }
    return first;
  }
  supplement(write) {
    if (this.pending.length) write(JSON.stringify({ additionalCandidates: this.pending.splice(0, BATCH_SIZE) }) + "\n");
  }
  read(message, allowed) {
    const append = !Array.isArray(message.candidates);
    const raw = append ? message.additionalCandidates : message.candidates;
    if (!Array.isArray(raw) || append && !this.remaining) return;
    this.remaining = append ? this.remaining - 1 : MAX_BATCHES - 1;
    const candidates = raw.slice(0, BATCH_SIZE).filter((item) => item && typeof item.address === "string" && item.address.length <= 128 && Number.isInteger(item.port) && item.port > 0 && item.port <= 65535).map(({ address, port }) => ({ address, port })).filter(allowed);
    return { append, candidates };
  }
};

// ../../packages/agent-net/src/doh.ts
var DOH_TIMEOUT_MS = 2e3;
var SYSTEM_LOOKUP_TIMEOUT_MS = 3e3;
var MAX_DOH_BODY_BYTES = 16 * 1024;
var FETCH_DOH_ENDPOINTS = [
  { url: (host) => `https://223.5.5.5/resolve?name=${encodeURIComponent(host)}&type=A` },
  {
    url: (host) => `https://1.1.1.1/dns-query?name=${encodeURIComponent(host)}&type=A`,
    headers: { accept: "application/dns-json" }
  }
];
var inFlightFetchDoh = /* @__PURE__ */ new Map();
function isIpv4Literal(address) {
  const parts = address.split(".");
  if (parts.length !== 4) return false;
  for (const part of parts) {
    if (part.length === 0 || part.length > 3) return false;
    if (part.length > 1 && part.charCodeAt(0) === 48) return false;
    let value = 0;
    for (let i = 0; i < part.length; i++) {
      const code = part.charCodeAt(i);
      if (code < 48 || code > 57) return false;
      value = value * 10 + (code - 48);
    }
    if (value > 255) return false;
  }
  return true;
}
function isFakeIp(address) {
  if (!isIpv4Literal(address)) return false;
  const first = address.indexOf(".");
  const second = address.indexOf(".", first + 1);
  if (Number(address.slice(0, first)) !== 198) return false;
  const octet = Number(address.slice(first + 1, second));
  return octet === 18 || octet === 19;
}
function splitHostPort(server2) {
  if (server2.startsWith("[")) {
    const close = server2.indexOf("]:");
    if (close > 1) return [server2.slice(1, close), Number(server2.slice(close + 2))];
    return ["", Number.NaN];
  }
  const index = server2.lastIndexOf(":");
  if (index <= 0) return ["", Number.NaN];
  return [server2.slice(0, index), Number(server2.slice(index + 1))];
}
function parseDohIpv4All(body) {
  let parsed;
  try {
    parsed = JSON.parse(body);
  } catch {
    return [];
  }
  if (parsed.Status !== 0 || !Array.isArray(parsed.Answer)) return [];
  const addresses = [];
  for (const record of parsed.Answer) {
    if (!record || typeof record !== "object") continue;
    const { type, data } = record;
    if (type === 1 && typeof data === "string" && isIpv4Literal(data) && !isFakeIp(data) && !addresses.includes(data)) {
      addresses.push(data);
    }
  }
  return addresses;
}
function selectRelayServerAddress(current, candidates, preferAlternate = false) {
  if (candidates.length === 0) return null;
  if (current === null || !candidates.includes(current)) return candidates[0] ?? null;
  if (!preferAlternate) return current;
  const ordered = [...new Set(candidates)].sort();
  const idx = ordered.indexOf(current);
  return ordered[(idx + 1) % ordered.length] ?? current;
}
function resolveHostsViaFetchDoh(host, options = {}) {
  const fetchFn = options.fetchImpl ?? globalThis.fetch;
  if (typeof fetchFn !== "function") return Promise.resolve([]);
  const timeoutMs = options.timeoutMs ?? DOH_TIMEOUT_MS;
  return new Promise((resolve) => {
    const controllers = [];
    let remaining = FETCH_DOH_ENDPOINTS.length;
    let settled = false;
    const settle = (value) => {
      if (settled) return;
      settled = true;
      for (const controller of controllers) {
        try {
          controller.abort();
        } catch {
        }
      }
      resolve(value);
    };
    for (const endpoint3 of FETCH_DOH_ENDPOINTS) {
      const controller = new AbortController();
      controllers.push(controller);
      const timer = setTimeout(() => {
        try {
          controller.abort();
        } catch {
        }
      }, timeoutMs);
      timer.unref?.();
      void (async () => {
        try {
          const response = await fetchFn(endpoint3.url(host), {
            method: "GET",
            headers: endpoint3.headers,
            signal: controller.signal
          });
          if (!response.ok) return [];
          const body = await response.text();
          if (body.length > MAX_DOH_BODY_BYTES) return [];
          return parseDohIpv4All(body);
        } catch {
          return [];
        } finally {
          clearTimeout(timer);
        }
      })().then((addresses) => {
        if (addresses.length > 0) {
          settle(addresses);
          return;
        }
        remaining -= 1;
        if (remaining === 0) settle([]);
      });
    }
  });
}
function resolveFetchDohAllDeduplicated(host, options) {
  if (options.fetchImpl) return resolveHostsViaFetchDoh(host, options);
  const existing = inFlightFetchDoh.get(host);
  if (existing) return existing;
  const pending = resolveHostsViaFetchDoh(host, options).catch(() => []).finally(() => {
    if (inFlightFetchDoh.get(host) === pending) inFlightFetchDoh.delete(host);
  });
  inFlightFetchDoh.set(host, pending);
  return pending;
}
function formatHostPort(address, port) {
  return address.includes(":") ? `[${address}]:${port}` : `${address}:${port}`;
}
async function resolveUdpServerCandidatesPortable(server2, options) {
  const [host, port] = splitHostPort(server2);
  if (!host || !Number.isInteger(port) || port < 1 || port > 65535) return [server2];
  if (isIpv4Literal(host) || host.includes(":")) return [server2];
  const timeoutMs = options.timeoutMs ?? SYSTEM_LOOKUP_TIMEOUT_MS;
  let timer;
  const late = new Promise((resolve) => {
    timer = setTimeout(() => resolve(null), timeoutMs);
    timer.unref?.();
  });
  let rawAddresses;
  try {
    const lookupPromise = options.systemLookupAll ? Promise.resolve(options.systemLookupAll(host)).catch(() => []) : Promise.resolve(options.systemLookup(host)).then((addr) => addr ? [addr] : []).catch(() => []);
    rawAddresses = await Promise.race([lookupPromise, late]);
  } finally {
    clearTimeout(timer);
  }
  const addresses = [];
  for (const addr of rawAddresses ?? []) {
    if (typeof addr === "string" && addr.length > 0 && !addresses.includes(addr)) addresses.push(addr);
  }
  if (addresses.length === 0) return [server2];
  if (!addresses.every((addr) => isFakeIp(addr))) {
    return addresses.filter((addr) => !isFakeIp(addr)).map((addr) => formatHostPort(addr, port));
  }
  let realRaw;
  if (options.resolveAllReal) {
    realRaw = await Promise.resolve(options.resolveAllReal(host)).catch(() => []);
  } else if (options.resolveReal) {
    const one = await Promise.resolve(options.resolveReal(host)).catch(() => null);
    realRaw = one ? [one] : [];
  } else {
    realRaw = await resolveFetchDohAllDeduplicated(host, { fetchImpl: options.fetchImpl, timeoutMs: options.dohTimeoutMs });
  }
  const real = [];
  for (const addr of realRaw) {
    if (typeof addr === "string" && isIpv4Literal(addr) && !isFakeIp(addr) && !real.includes(addr)) real.push(addr);
  }
  const chosen = real.length > 0 ? real : addresses;
  return chosen.map((addr) => formatHostPort(addr, port));
}

// ../../packages/agent-net/src/webrtcOverlay.ts
var AGENT_NET_WEBRTC_CAPABILITY = "webrtc-datagram-v1";
var AGENT_NET_WEBRTC_RESPONDER_CAPABILITY = "webrtc-responder-v1";
var AGENT_NET_WEBRTC_MAX_SDP_BYTES = 24576;
var AGENT_NET_WEBRTC_CONTROL_MAX_BYTES = 32768;
var MAX_OUTBOUND_SIGNAL_LINE_BYTES = AGENT_NET_WEBRTC_CONTROL_MAX_BYTES - 2048;
var AGENT_NET_WEBRTC_MAX_DATAGRAM_BYTES = 16384;
var textEncoder = new TextEncoder();
var RTC_FRAME_DATAGRAM = 0;
var RTC_FRAME_PING = 1;
var RTC_FRAME_PONG = 2;
var RTC_FRAME_ACTIVE = 3;
function isNoiseHandshakeDatagram(datagram) {
  const type = datagram[0];
  return datagram.byteLength > 0 && (type === 129 || type === 130 || type === 131);
}
var DEFAULT_CLOUDFLARE_STUN_SERVERS = Object.freeze([
  Object.freeze({ urls: ["stun:stun.cloudflare.com:3478"] })
]);
var AGENT_NET_RTC_CAPACITY_ERROR = "RTC_CAPACITY";
function isAgentNetRtcCapacityError(error) {
  return error instanceof Error && error.message === AGENT_NET_RTC_CAPACITY_ERROR;
}
var RTC_UNAVAILABLE_ERRORS = /* @__PURE__ */ new Set([
  "RTC_UNAVAILABLE",
  "RTC_RUNTIME_UNAVAILABLE",
  "RTC_RUNTIME_CLOSED",
  "RTC_SESSION_CLOSED"
]);
function runtimeFailureReason(error) {
  if (isAgentNetRtcCapacityError(error)) return "runtime-capacity";
  return error instanceof Error && RTC_UNAVAILABLE_ERRORS.has(error.message) ? "runtime-unavailable" : null;
}
function isRuntimeFailureReason(reason) {
  return reason === "runtime-capacity" || reason === "runtime-unavailable";
}
var RETRY_MEMORY_MS = 30 * 6e4;
var ICE_URL_RE = /^(stun|turn|turns):([a-zA-Z0-9.-]+):(\d{1,5})(\?transport=(udp|tcp))?$/;
var IPV4_LITERAL_RE = /^\d{1,3}(?:\.\d{1,3}){3}$/;
var ATTEMPT_ID_RE = /^[a-zA-Z0-9_-]{1,64}$/;
var INITIAL_RETRY_MAX_MS = 6e4;
var ALLOWED_EXACT_ICE_HOSTS = /* @__PURE__ */ new Set([
  "stun.cloudflare.com",
  "turn.cloudflare.com"
]);
var ALLOWED_ICE_HOST_SUFFIXES = [
  ".turn.cloudflare.com",
  ".cindy.app",
  ".cindy.com.cn"
];
function isAllowedIceHostname(host) {
  const lower = host.toLowerCase();
  if (!lower || lower.length > 253 || IPV4_LITERAL_RE.test(lower)) return false;
  if (lower.split(".").some((label) => !/^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$/.test(label))) {
    return false;
  }
  if (ALLOWED_EXACT_ICE_HOSTS.has(lower)) return true;
  return ALLOWED_ICE_HOST_SUFFIXES.some((suffix) => lower.endsWith(suffix));
}
function validateAgentNetIceServers(value) {
  if (!Array.isArray(value) || value.length === 0 || value.length > 4) return [];
  const valid2 = [];
  for (const raw of value) {
    if (!raw || typeof raw !== "object") return [];
    const entry = raw;
    const rawUrls = typeof entry.urls === "string" ? [entry.urls] : entry.urls;
    if (!Array.isArray(rawUrls) || rawUrls.length === 0 || rawUrls.length > 8) return [];
    const urls = [];
    let needsAuth = false;
    for (const item of rawUrls) {
      if (typeof item !== "string" || item.length === 0 || item.length > 512) return [];
      const match = ICE_URL_RE.exec(item);
      if (!match) return [];
      const scheme = match[1];
      const host = match[2];
      const port = Number(match[3]);
      const query = match[4];
      const transport = match[5];
      if (!Number.isInteger(port) || port < 1 || port > 65535) return [];
      if (!isAllowedIceHostname(host)) return [];
      if (scheme === "stun" && query) return [];
      if (scheme === "turns" && query && transport !== "tcp") return [];
      if (scheme === "turn" || scheme === "turns") needsAuth = true;
      urls.push(item);
    }
    if (needsAuth) {
      if (typeof entry.username !== "string" || entry.username.length === 0 || entry.username.length > 256 || typeof entry.credential !== "string" || entry.credential.length === 0 || entry.credential.length > 256) {
        return [];
      }
      valid2.push({ urls, username: entry.username, credential: entry.credential });
    } else {
      valid2.push({ urls });
    }
  }
  return valid2;
}
function selectRelayTlsIceServers(servers) {
  const tiers = [[], [], [], []];
  const stunUrls = [];
  const seenStun = /* @__PURE__ */ new Set();
  for (const server2 of servers) {
    const rawUrls = Array.isArray(server2.urls) ? server2.urls : [];
    const hasAuth = typeof server2.username === "string" && server2.username.length > 0 && typeof server2.credential === "string" && server2.credential.length > 0;
    const perTier = [[], [], [], []];
    const seenPerTier = [/* @__PURE__ */ new Set(), /* @__PURE__ */ new Set(), /* @__PURE__ */ new Set(), /* @__PURE__ */ new Set()];
    for (const url of rawUrls) {
      if (typeof url !== "string") continue;
      const match = ICE_URL_RE.exec(url);
      if (!match) continue;
      const scheme = match[1];
      const host = match[2];
      const port = Number(match[3]);
      const query = match[4];
      const transport = match[5];
      if (!Number.isInteger(port) || port < 1 || port > 65535 || !isAllowedIceHostname(host)) continue;
      if (scheme === "stun") {
        if (!query && !seenStun.has(url) && stunUrls.length < 8) {
          seenStun.add(url);
          stunUrls.push(url);
        }
        continue;
      }
      if (!hasAuth) continue;
      if (scheme === "turns" && query && transport !== "tcp") continue;
      let tier = -1;
      if (scheme === "turns" && port === 443) tier = 0;
      else if (scheme === "turns") tier = 1;
      else if (scheme === "turn" && transport === "tcp" && (port === 443 || port === 80)) tier = 2;
      else if (scheme === "turn" && transport === "tcp") tier = 3;
      if (tier >= 0 && !seenPerTier[tier].has(url) && perTier[tier].length < 8) {
        seenPerTier[tier].add(url);
        perTier[tier].push(url);
      }
    }
    for (let i = 0; i < 4; i += 1) {
      if (perTier[i].length > 0 && tiers[i].length < 4) {
        tiers[i].push({
          urls: perTier[i],
          username: server2.username,
          credential: server2.credential
        });
      }
    }
  }
  const chosen = tiers.find((bucket) => bucket.length > 0);
  if (!chosen) return null;
  const local = chosen.slice(0, 4);
  const remote = stunUrls.length > 0 ? [{ urls: stunUrls }, ...local.slice(0, 3)] : local.slice(0, 4);
  return { local, remote };
}
function isTcpHostCandidateLine(line) {
  if (!line.startsWith("a=candidate:")) return false;
  const parts = line.slice("a=candidate:".length).trim().split(/\s+/);
  if (parts.length < 8) return false;
  return parts[2].toLowerCase() === "tcp" && parts[6].toLowerCase() === "typ" && parts[7].toLowerCase() === "host";
}
function stripTcpHostCandidatesFromSdp(sdp) {
  if (!sdp.includes("a=candidate:")) return sdp;
  const eol = sdp.includes("\r\n") ? "\r\n" : "\n";
  const hasTrailingEol = sdp.endsWith("\n");
  const lines = sdp.split(/\r?\n/);
  if (hasTrailingEol) lines.pop();
  let changed = false;
  const filtered = [];
  for (const line of lines) {
    if (isTcpHostCandidateLine(line)) {
      changed = true;
      continue;
    }
    filtered.push(line);
  }
  if (!changed) return sdp;
  return filtered.join(eol) + (hasTrailingEol ? eol : "");
}
function parseAgentNetRtcSignal(value) {
  if (!value || typeof value !== "object") return null;
  const v = value;
  if (v.v !== 1 || typeof v.id !== "string" || !ATTEMPT_ID_RE.test(v.id)) return null;
  if (v.action === "close") {
    return { v: 1, id: v.id, action: "close", ...v.reason === "capacity" ? { reason: "capacity" } : {} };
  }
  if (v.action === "answer") {
    if (typeof v.sdp !== "string" || v.sdp.length === 0 || v.sdp.length > AGENT_NET_WEBRTC_MAX_SDP_BYTES) return null;
    return { v: 1, id: v.id, action: "answer", sdp: v.sdp };
  }
  if (v.action === "offer") {
    if (typeof v.sdp !== "string" || v.sdp.length === 0 || v.sdp.length > AGENT_NET_WEBRTC_MAX_SDP_BYTES) return null;
    const iceServers = v.iceServers !== void 0 ? validateAgentNetIceServers(v.iceServers) : void 0;
    return {
      v: 1,
      id: v.id,
      action: "offer",
      sdp: v.sdp,
      ...iceServers && iceServers.length > 0 ? { iceServers } : {}
    };
  }
  return null;
}
function encodeRtcFrame(kind, payload) {
  const frame = new Uint8Array(1 + payload.byteLength);
  frame[0] = kind;
  frame.set(payload, 1);
  return frame;
}
function encodeRtcPing(nonce) {
  return encodeRtcFrame(RTC_FRAME_PING, nonce);
}
function encodeRtcPong(nonce) {
  return encodeRtcFrame(RTC_FRAME_PONG, nonce);
}
function encodeRtcActive(active) {
  const frame = new Uint8Array(2);
  frame[0] = RTC_FRAME_ACTIVE;
  frame[1] = active ? 1 : 0;
  return frame;
}
function makePingNonce(seq) {
  const buf = new Uint8Array(8);
  const view = new DataView(buf.buffer);
  view.setUint32(0, seq >>> 0, false);
  view.setUint32(4, Math.floor(Math.random() * 4294967295) >>> 0, false);
  return buf;
}
function nonceKey(bytes) {
  if (bytes.byteLength !== 8) return "";
  const view = new DataView(bytes.buffer, bytes.byteOffset, 8);
  return `${view.getUint32(0, false)}:${view.getUint32(4, false)}`;
}
function unrefTimer2(timer) {
  timer.unref?.();
}
var HIGH_RTT_CONFIRMATION_MS = 220;
var SLOW_WEBRTC_SIGNAL_MS = 1500;
var SLOW_WEBRTC_CLOSE_MS = 200;
var RELAY_TLS_STICKY_MS = 10 * 6e4;
var RELAY_TLS_FAST_RETRY_MS = 1e3;
var RELAY_TLS_MAX_CONSECUTIVE_FAILURES = 2;
var POST_ANSWER_HIGH_RTT_THRESHOLD_MS = 800;
var POST_ANSWER_MAX_TIMEOUT_MS = 25e3;
var POST_ANSWER_RTT_MULTIPLIER = 10;
var DIRECT_UDP_FALLBACK_GRACE_MS = 2500;
var DEGRADED_RTT_MARGIN_MS = 50;
var DEGRADED_RTT_CONSECUTIVE_PONGS = 2;
var SEND_DROP_LOG_INTERVAL_MS = 5e3;
var PAIR_TYPE_RE = /^(host|srflx|prflx|relay)-(host|srflx|prflx|relay)$/;
function sanitizePairType(value) {
  return typeof value === "string" && PAIR_TYPE_RE.test(value) ? value : null;
}
var AgentNetWebRtcOverlay = class {
  constructor(options) {
    __publicField(this, "options", options);
    __publicField(this, "peers", /* @__PURE__ */ new Map());
    __publicField(this, "detachedRetries");
    __publicField(this, "rttHysteresisMs");
    __publicField(this, "negotiationTimeoutMs");
    __publicField(this, "hasExplicitNegotiationTimeout");
    __publicField(this, "pingIntervalMs");
    __publicField(this, "pingTimeoutMs");
    __publicField(this, "retryBaseMs");
    __publicField(this, "retryMaxMs");
    __publicField(this, "slowerRetryMs");
    __publicField(this, "stableResetMs");
    __publicField(this, "verifySamples");
    __publicField(this, "offerStaggerMs");
    __publicField(this, "directUdpFallbackGraceMs");
    __publicField(this, "degradedRttMarginMs");
    __publicField(this, "now");
    __publicField(this, "offAvailability");
    __publicField(this, "closed", false);
    __publicField(this, "networkEpoch", 0);
    __publicField(this, "nextAttemptSeq", 0);
    __publicField(this, "nextPingSeq", 0);
    __publicField(this, "offersInFlight", 0);
    __publicField(this, "nextOfferSlotAt", 0);
    this.detachedRetries = options.retryMemory ?? /* @__PURE__ */ new Map();
    this.rttHysteresisMs = options.rttHysteresisMs ?? 15;
    this.hasExplicitNegotiationTimeout = options.negotiationTimeoutMs !== void 0;
    this.negotiationTimeoutMs = options.negotiationTimeoutMs ?? 15e3;
    this.pingIntervalMs = options.pingIntervalMs ?? 5e3;
    this.pingTimeoutMs = options.pingTimeoutMs ?? 3500;
    this.retryBaseMs = options.retryBaseMs ?? 5e3;
    this.retryMaxMs = options.retryMaxMs ?? 9e5;
    this.slowerRetryMs = options.slowerRetryMs ?? 6e4;
    this.stableResetMs = typeof options.stableResetMs === "number" && Number.isFinite(options.stableResetMs) ? Math.max(0, options.stableResetMs) : 3e4;
    this.verifySamples = typeof options.verifySamples === "number" && Number.isInteger(options.verifySamples) && options.verifySamples >= 1 ? options.verifySamples : 3;
    this.offerStaggerMs = typeof options.offerStaggerMs === "number" && Number.isFinite(options.offerStaggerMs) ? Math.max(0, options.offerStaggerMs) : 250;
    this.directUdpFallbackGraceMs = typeof options.directUdpFallbackGraceMs === "number" && Number.isFinite(options.directUdpFallbackGraceMs) ? Math.max(0, options.directUdpFallbackGraceMs) : DIRECT_UDP_FALLBACK_GRACE_MS;
    this.degradedRttMarginMs = typeof options.degradedRttMarginMs === "number" && Number.isFinite(options.degradedRttMarginMs) ? Math.max(0, options.degradedRttMarginMs) : DEGRADED_RTT_MARGIN_MS;
    this.now = options.now ?? (() => performance.now());
    this.offAvailability = options.runtime.onAvailabilityChanged?.((available) => {
      this.handleAvailabilityChanged(available);
    }) ?? null;
  }
  capabilityMessage() {
    return {
      rtc: this.options.role === "responder" ? [AGENT_NET_WEBRTC_CAPABILITY, AGENT_NET_WEBRTC_RESPONDER_CAPABILITY] : [AGENT_NET_WEBRTC_CAPABILITY]
    };
  }
  attachPeer(deviceId, port) {
    if (this.closed) return;
    const nowMs = this.now();
    const existing = this.peers.get(deviceId);
    const preservedGraceUntil = existing?.directUdpGraceUntil !== null && existing?.directUdpGraceUntil !== void 0 && existing.directUdpGraceUntil > nowMs ? existing.directUdpGraceUntil : null;
    if (existing) {
      this.rememberRetry(existing);
      this.cleanupPeer(existing, true);
    }
    const saved = this.detachedRetries.get(deviceId);
    this.detachedRetries.delete(deviceId);
    const hasRetry = saved !== void 0 && (saved.failures > 0 || (saved.slowerFailures ?? 0) > 0 || (saved.runtimeFailures ?? 0) > 0) && nowMs - saved.retryAt < RETRY_MEMORY_MS;
    const directPreferred = port.isDirectPreferred?.() === true || hasRetry && saved.directPreferred === true;
    const hasRelayTls = !directPreferred && saved !== void 0 && typeof saved.relayTlsUntil === "number" && saved.relayTlsUntil > nowMs;
    const retryAt = hasRetry ? saved.retryAt : null;
    const peer = {
      deviceId,
      port,
      capable: false,
      peerResponds: false,
      relayPreferred: port.isRelayPreferred?.() === true,
      directPreferred,
      directUdpAvailable: port.isDirectUdp?.() === true,
      directUdpGraceUntil: preservedGraceUntil,
      active: false,
      route: null,
      rttMs: null,
      failures: hasRetry ? saved.failures : 0,
      slowerFailures: hasRetry ? saved.slowerFailures ?? 0 : 0,
      runtimeFailures: hasRetry ? saved.runtimeFailures ?? 0 : 0,
      negotiationFailures: hasRetry ? saved.negotiationFailures : 0,
      retryAt,
      icePolicyMode: hasRelayTls ? "relay-tls" : "all",
      relayTlsUntil: hasRelayTls ? saved.relayTlsUntil : null,
      relayTlsFailures: hasRelayTls ? saved.relayTlsFailures ?? 0 : 0,
      relayTlsFastRetryUsed: hasRelayTls,
      responderCooldownUntil: 0,
      attempt: null,
      retryTimer: null
    };
    this.peers.set(deviceId, peer);
    try {
      port.sendControl(this.capabilityMessage());
    } catch {
    }
  }
  detachPeer(deviceId, port) {
    const peer = this.peers.get(deviceId);
    if (!peer) return;
    if (port && peer.port !== port) return;
    this.peers.delete(deviceId);
    this.rememberRetry(peer);
    this.cleanupPeer(peer, false);
  }
  interruptedRetryAt(peer, nowMs) {
    if (!peer.attempt) return null;
    if (peer.runtimeFailures > 0) return nowMs + this.computeRuntimeRetryDelayMs(peer.runtimeFailures);
    if (peer.failures > 0) return nowMs + this.computeFailureRetryDelayMs(peer.failures, "");
    if (peer.slowerFailures > 0) return nowMs + this.computeSlowerRetryDelayMs(peer.slowerFailures);
    return null;
  }
  rememberRetry(peer) {
    const {
      deviceId,
      failures,
      slowerFailures,
      runtimeFailures,
      negotiationFailures,
      directPreferred,
      icePolicyMode,
      relayTlsUntil,
      relayTlsFailures
    } = peer;
    this.detachedRetries.delete(deviceId);
    if (this.options.role !== "initiator") return;
    const nowMs = this.now();
    const pendingRetryAt = peer.retryAt ?? this.interruptedRetryAt(peer, nowMs);
    const hasRetry = (failures > 0 || slowerFailures > 0 || runtimeFailures > 0) && pendingRetryAt !== null;
    const hasRelayTls = icePolicyMode === "relay-tls" && relayTlsUntil !== null && relayTlsUntil > nowMs;
    if (!hasRetry && !hasRelayTls) return;
    const retryAt = hasRetry ? pendingRetryAt : nowMs;
    if (this.detachedRetries.size >= 128) {
      const oldest = this.detachedRetries.keys().next().value;
      if (oldest !== void 0) this.detachedRetries.delete(oldest);
    }
    this.detachedRetries.set(deviceId, {
      failures: hasRetry ? failures : 0,
      slowerFailures: hasRetry ? slowerFailures : 0,
      runtimeFailures: hasRetry ? runtimeFailures : 0,
      negotiationFailures: hasRetry ? negotiationFailures : 0,
      directPreferred,
      retryAt,
      ...hasRelayTls ? { relayTlsUntil, relayTlsFailures } : {}
    });
  }
  resetRelayTlsState(peer, resetFastRetry = true) {
    peer.icePolicyMode = "all";
    peer.relayTlsUntil = null;
    peer.relayTlsFailures = 0;
    if (resetFastRetry) peer.relayTlsFastRetryUsed = false;
  }
  setRelayPreferred(deviceId, preferred, port) {
    const peer = this.peers.get(deviceId);
    if (!peer || port && peer.port !== port || peer.relayPreferred === preferred) return;
    peer.relayPreferred = preferred;
    if (preferred) {
      if (peer.retryTimer) {
        clearTimeout(peer.retryTimer);
        peer.retryTimer = null;
      }
      if (peer.attempt) {
        this.teardownAttempt(peer, peer.attempt, true);
      } else {
        this.setPeerActive(peer, false, null, null);
      }
    } else if (this.options.role === "initiator" && peer.capable && peer.peerResponds && !peer.attempt) {
      this.resumeOffer(peer);
    }
  }
  setDirectPreferred(deviceId, preferred, port, retryNow = false) {
    const peer = this.peers.get(deviceId);
    if (!peer || port && peer.port !== port || peer.directPreferred === preferred && !retryNow) return;
    peer.directPreferred = preferred;
    if (!preferred) return;
    this.resetRelayTlsState(peer);
    if (peer.relayPreferred || peer.port.isRelayPreferred?.() || peer.port.isDirectUdp?.()) return;
    if (this.options.role === "initiator" && peer.attempt?.icePolicyMode === "relay-tls") {
      this.teardownAttempt(peer, peer.attempt, true);
    }
    if (this.options.role === "initiator" && peer.capable && peer.peerResponds && !peer.attempt) {
      if (peer.retryTimer) {
        clearTimeout(peer.retryTimer);
        peer.retryTimer = null;
      }
      this.clearRetryBackoff(peer);
      this.startOffer(peer);
    }
  }
  setDirectUdp(deviceId, directUdp, port, options) {
    const peer = this.peers.get(deviceId);
    if (!peer || port && peer.port !== port) return;
    if (directUdp) {
      peer.directUdpAvailable = true;
      peer.directUdpGraceUntil = null;
      if (peer.retryTimer) {
        clearTimeout(peer.retryTimer);
        peer.retryTimer = null;
      }
      if (peer.failures === 0 && peer.slowerFailures === 0) {
        peer.retryAt = null;
      }
      if (peer.attempt) {
        this.teardownAttempt(peer, peer.attempt, true);
      } else if (peer.active) {
        this.setPeerActive(peer, false, null, null);
      }
      return;
    }
    const wasDirectUdp = peer.directUdpAvailable;
    peer.directUdpAvailable = false;
    if (wasDirectUdp && this.directUdpFallbackGraceMs > 0 && options?.bypassFallbackGrace !== true) {
      peer.directUdpGraceUntil = this.now() + this.directUdpFallbackGraceMs;
    }
    if (this.options.role === "initiator" && peer.capable && peer.peerResponds && !peer.relayPreferred && !peer.port.isRelayPreferred?.() && !peer.port.isDirectUdp?.() && !peer.attempt) {
      const graceRemaining = peer.directUdpGraceUntil === null ? 0 : Math.max(0, Math.ceil(peer.directUdpGraceUntil - this.now()));
      if (graceRemaining > 0) {
        this.resumeOffer(peer, this.waitsOnRuntimeOnly(peer) ? "runtime-recovery" : "control");
        return;
      }
      if (!peer.retryTimer) this.resumeOffer(peer);
    }
  }
  isActive(deviceId) {
    const peer = this.peers.get(deviceId);
    return Boolean(peer?.active && peer.attempt?.open && !peer.attempt.closed);
  }
  webrtcRoute(deviceId) {
    const peer = this.peers.get(deviceId);
    return peer?.active ? peer.route : null;
  }
  rttMs(deviceId) {
    const peer = this.peers.get(deviceId);
    return peer?.active ? peer.rttMs : null;
  }
  send(deviceId, datagram) {
    if (isNoiseHandshakeDatagram(datagram)) return false;
    const peer = this.peers.get(deviceId);
    if (!peer || peer.relayPreferred || peer.port.isRelayPreferred?.() === true || !peer.active || !peer.attempt || !peer.attempt.open || peer.attempt.closed) {
      return false;
    }
    if (datagram.byteLength === 0 || datagram.byteLength + 1 > AGENT_NET_WEBRTC_MAX_DATAGRAM_BYTES) {
      return false;
    }
    const attempt = peer.attempt;
    try {
      const sent = attempt.session.send(encodeRtcFrame(RTC_FRAME_DATAGRAM, datagram));
      if (!sent) {
        if (attempt.closed || !attempt.open || !peer.active || peer.attempt !== attempt) {
          return false;
        }
        attempt.sendDroppedCount += 1;
        const nowMs = this.now();
        if (nowMs - attempt.sendDropLastLoggedAt >= SEND_DROP_LOG_INTERVAL_MS) {
          attempt.sendDropLastLoggedAt = nowMs;
          this.options.onLog?.(
            "warn",
            `agent-net webrtc(${attempt.route}) send dropped peer=${peer.deviceId.slice(0, 8)} dropped=${attempt.sendDroppedCount}`
          );
        }
      }
      return true;
    } catch {
      this.failAttempt(peer, attempt, "send-failed");
      return false;
    }
  }
  onControl(deviceId, message, port) {
    if (this.closed) return;
    const peer = this.peers.get(deviceId);
    if (!peer || port && peer.port !== port) return;
    if (Array.isArray(message.rtc) && message.rtc.includes(AGENT_NET_WEBRTC_CAPABILITY)) {
      const peerResponds = message.rtc.includes(AGENT_NET_WEBRTC_RESPONDER_CAPABILITY);
      const newlyEligible = !peer.capable || !peer.peerResponds && peerResponds;
      peer.capable = true;
      if (peerResponds) peer.peerResponds = true;
      if (newlyEligible && this.options.role === "initiator" && peer.peerResponds && !peer.attempt) {
        this.resumeOffer(peer);
      }
    }
    if (message.rtcSignal !== void 0) {
      const signal = parseAgentNetRtcSignal(message.rtcSignal);
      if (!signal) return;
      this.handleSignal(peer, signal);
    }
  }
  noteDirectStall(deviceId) {
    if (this.closed) return false;
    const peer = this.peers.get(deviceId);
    const attempt = peer?.attempt;
    if (!peer || !attempt || !peer.active || attempt.route !== "direct") return false;
    this.failAttempt(peer, attempt, "direct-stall");
    return true;
  }
  networkChanged(options) {
    if (this.closed) return;
    const resetBackoff = options?.resetBackoff !== false;
    if (resetBackoff) {
      this.networkEpoch += 1;
      this.detachedRetries.clear();
      this.nextOfferSlotAt = 0;
    }
    for (const peer of this.peers.values()) {
      if (resetBackoff) {
        this.clearRetryBackoff(peer);
        peer.negotiationFailures = 0;
        this.resetRelayTlsState(peer);
        peer.responderCooldownUntil = 0;
        peer.directUdpAvailable = peer.port.isDirectUdp?.() === true;
        peer.directUdpGraceUntil = null;
        if (peer.retryTimer) {
          clearTimeout(peer.retryTimer);
          peer.retryTimer = null;
        }
        const attempt = peer.attempt;
        if (attempt && attempt.open && this.options.role === "initiator") {
          const replaceProbe = attempt.pingTimeout !== null || attempt.pendingPings.size > 0;
          this.resetPathProbes(attempt);
          attempt.baselineRelayRttMs = null;
          if (replaceProbe) this.sendPing(peer, attempt);
        }
      }
      if (this.options.role === "initiator" && peer.capable && peer.peerResponds && !peer.relayPreferred && !peer.port.isRelayPreferred?.() && !peer.port.isDirectUdp?.() && !peer.attempt && (resetBackoff || peer.failures === 0 && (!peer.retryTimer || this.waitsOnRuntimeOnly(peer)))) {
        if (resetBackoff) this.startOffer(peer);
        else this.resumeOffer(peer, "runtime-recovery");
      }
    }
  }
  isRuntimeAvailable() {
    return this.options.runtime.isAvailable?.() !== false;
  }
  handleAvailabilityChanged(available) {
    if (this.closed) return;
    if (!available) {
      this.nextOfferSlotAt = 0;
      for (const peer of this.peers.values()) {
        if (peer.retryTimer) {
          clearTimeout(peer.retryTimer);
          peer.retryTimer = null;
        }
      }
      return;
    }
    for (const peer of this.peers.values()) {
      if (this.options.role === "initiator" && peer.capable && peer.peerResponds && !peer.relayPreferred && !peer.port.isRelayPreferred?.() && !peer.port.isDirectUdp?.() && !peer.attempt && !peer.retryTimer) {
        this.resumeOffer(peer, "runtime-recovery");
      }
    }
  }
  clearRetryBackoff(peer) {
    peer.failures = 0;
    peer.slowerFailures = 0;
    peer.runtimeFailures = 0;
    peer.retryAt = null;
    peer.directUdpGraceUntil = null;
  }
  waitsOnRuntimeOnly(peer) {
    return peer.runtimeFailures > 0 && peer.failures === 0 && peer.slowerFailures === 0;
  }
  resumeOffer(peer, source = "control") {
    const keepRuntimeDelay = source === "control" && peer.runtimeFailures > 0;
    const preserveRetryBackoff = peer.failures > 0 || peer.slowerFailures > 0 || keepRuntimeDelay;
    const retryRemaining = preserveRetryBackoff ? peer.retryAt !== null ? Math.max(0, Math.ceil(peer.retryAt - this.now())) : this.computeFailureRetryDelayMs(peer.failures, "") : 0;
    const graceRemaining = peer.directUdpGraceUntil === null ? 0 : Math.max(0, Math.ceil(peer.directUdpGraceUntil - this.now()));
    const remaining = Math.max(retryRemaining, graceRemaining);
    if (remaining > 0) {
      if (source === "runtime-recovery" && this.waitsOnRuntimeOnly(peer) && peer.retryTimer) {
        clearTimeout(peer.retryTimer);
        peer.retryTimer = null;
      }
      this.scheduleRetry(peer, remaining);
      return;
    }
    this.startOffer(peer);
  }
  close() {
    if (this.closed) return;
    this.closed = true;
    this.offAvailability?.();
    for (const peer of this.peers.values()) {
      this.rememberRetry(peer);
      this.cleanupPeer(peer, false);
    }
    this.peers.clear();
  }
  setPeerActive(peer, active, rttMs, route) {
    const nextRoute = active ? route ?? "direct" : null;
    const routeChanged = peer.active !== active || peer.route !== nextRoute;
    peer.active = active;
    peer.route = nextRoute;
    peer.rttMs = active ? rttMs : null;
    if (routeChanged) {
      peer.port.onActiveChanged?.(active, peer.rttMs, peer.route);
    }
  }
  handleSignal(peer, signal) {
    if (signal.action === "close") {
      const attempt = peer.attempt;
      if (attempt && attempt.id === signal.id) {
        const capacityDecline = this.options.role === "initiator" && !attempt.open && signal.reason === "capacity";
        this.failAttempt(peer, attempt, capacityDecline ? "runtime-capacity" : "peer-closed", false);
      }
      return;
    }
    if (signal.action === "offer") {
      if (this.options.role !== "responder") return;
      if (peer.relayPreferred || peer.port.isRelayPreferred?.() || peer.port.isDirectUdp?.() || peer.responderCooldownUntil > 0 && this.now() < peer.responderCooldownUntil) {
        this.sendSignal(peer, { v: 1, id: signal.id, action: "close" });
        return;
      }
      peer.capable = true;
      if (peer.attempt) this.teardownAttempt(peer, peer.attempt, false);
      this.acceptOffer(peer, signal.id, signal.sdp, signal.iceServers);
      return;
    }
    if (signal.action === "answer") {
      if (this.options.role !== "initiator") return;
      const attempt = peer.attempt;
      if (!attempt || attempt.closed || attempt.id !== signal.id) return;
      if (!attempt.open) attempt.stage = "open";
      this.armPostAnswerNegotiationTimer(peer, attempt);
      const answerStartedAt = this.now();
      void attempt.session.answer(stripTcpHostCandidatesFromSdp(signal.sdp)).then(() => {
        const elapsedMs = Math.max(0, Math.round(this.now() - answerStartedAt));
        if (elapsedMs >= SLOW_WEBRTC_SIGNAL_MS) {
          this.options.onLog?.(
            "warn",
            `agent-net webrtc slow answer peer=${peer.deviceId.slice(0, 8)} elapsedMs=${elapsedMs}`
          );
        }
      }).catch((error) => {
        this.failAttempt(peer, attempt, runtimeFailureReason(error) ?? "answer-failed");
      });
    }
  }
  finishOffer(attempt) {
    if (!attempt.offering) return;
    attempt.offering = false;
    this.offersInFlight = Math.max(0, this.offersInFlight - 1);
  }
  startOffer(peer, staggered = false) {
    if (this.closed || this.peers.get(peer.deviceId) !== peer || !peer.capable || !peer.peerResponds || peer.relayPreferred || peer.port.isRelayPreferred?.() || peer.port.isDirectUdp?.() || peer.attempt) {
      return;
    }
    if (peer.retryTimer) {
      clearTimeout(peer.retryTimer);
      peer.retryTimer = null;
    }
    peer.retryAt = null;
    peer.directUdpGraceUntil = null;
    if (!this.isRuntimeAvailable()) {
      if (this.offAvailability === null) this.scheduleRetry(peer, this.retryBaseMs);
      return;
    }
    const nowMs = this.now();
    if (peer.icePolicyMode === "relay-tls" && (peer.directPreferred || peer.port.isDirectPreferred?.() === true || peer.relayTlsUntil !== null && nowMs >= peer.relayTlsUntil)) {
      this.resetRelayTlsState(peer);
    }
    if (!staggered && this.offerStaggerMs > 0 && (this.offersInFlight > 0 || nowMs < this.nextOfferSlotAt)) {
      const slotAt = Math.max(nowMs, this.nextOfferSlotAt) + this.offerStaggerMs;
      this.nextOfferSlotAt = slotAt;
      this.scheduleRetry(peer, Math.max(1, Math.round(slotAt - nowMs)), true);
      return;
    }
    if (!staggered) {
      this.nextOfferSlotAt = nowMs;
    }
    const id = `rtc-${++this.nextAttemptSeq}-${Math.random().toString(36).slice(2, 8)}`;
    const created = this.createAttempt(peer, id);
    if (created === "unavailable") {
      if (this.isRuntimeAvailable() || this.offAvailability === null) {
        this.scheduleFailureRetry(peer, "runtime-unavailable");
      }
      return;
    }
    if (created === "runtime-capacity" || created === "runtime-unavailable") {
      this.scheduleFailureRetry(peer, created);
      return;
    }
    const attempt = created;
    attempt.offering = true;
    this.offersInFlight += 1;
    peer.attempt = attempt;
    void (async () => {
      try {
        let iceServers = DEFAULT_CLOUDFLARE_STUN_SERVERS;
        if (this.options.runtime.loadIceServers) {
          try {
            const loaded = await this.options.runtime.loadIceServers();
            const sanitized = validateAgentNetIceServers(loaded);
            if (sanitized.length > 0) iceServers = sanitized;
          } catch {
          }
        }
        if (attempt.closed || peer.attempt !== attempt || this.closed) return;
        const relayTlsSelection = this.options.runtime.supportsIceTransportPolicy === true ? selectRelayTlsIceServers(iceServers) : null;
        attempt.hasRelayTlsServers = relayTlsSelection !== null;
        const useRelayTls = peer.icePolicyMode === "relay-tls" && relayTlsSelection !== null && !peer.directPreferred && peer.port.isDirectPreferred?.() !== true;
        attempt.icePolicyMode = useRelayTls ? "relay-tls" : "all";
        const localIceServers = useRelayTls ? relayTlsSelection.local : iceServers;
        const remoteIceServers = useRelayTls ? relayTlsSelection.remote : iceServers;
        const offerStartedAt = this.now();
        const rawOfferSdp = useRelayTls ? await attempt.session.offer(localIceServers, { iceTransportPolicy: "relay" }) : await attempt.session.offer(localIceServers);
        const sdp = stripTcpHostCandidatesFromSdp(rawOfferSdp);
        const offerElapsedMs = Math.max(0, Math.round(this.now() - offerStartedAt));
        if (offerElapsedMs >= SLOW_WEBRTC_SIGNAL_MS) {
          this.options.onLog?.(
            "warn",
            `agent-net webrtc slow offer peer=${peer.deviceId.slice(0, 8)} elapsedMs=${offerElapsedMs}`
          );
        }
        if (attempt.closed || peer.attempt !== attempt || this.closed) return;
        attempt.stage = "answer";
        const sent = this.sendSignal(peer, {
          v: 1,
          id,
          action: "offer",
          sdp,
          iceServers: [...remoteIceServers]
        });
        if (!sent) {
          this.failAttempt(peer, attempt, "signal-oversized", false);
        }
      } finally {
        this.finishOffer(attempt);
      }
    })().catch((error) => {
      const unavailable = !this.isRuntimeAvailable() || error instanceof Error && error.message === "RTC_UNAVAILABLE";
      this.failAttempt(
        peer,
        attempt,
        unavailable ? "suspended" : runtimeFailureReason(error) ?? "offer-failed",
        !unavailable
      );
    });
  }
  acceptOffer(peer, id, offerSdp, peerIceServers) {
    if (!this.isRuntimeAvailable()) {
      this.sendSignal(peer, { v: 1, id, action: "close" });
      return;
    }
    const created = this.createAttempt(peer, id);
    if (typeof created === "string") {
      this.sendSignal(peer, {
        v: 1,
        id,
        action: "close",
        ...created === "runtime-capacity" ? { reason: "capacity" } : {}
      });
      return;
    }
    const attempt = created;
    peer.attempt = attempt;
    const iceServers = peerIceServers && peerIceServers.length > 0 ? peerIceServers : DEFAULT_CLOUDFLARE_STUN_SERVERS;
    void attempt.session.accept(stripTcpHostCandidatesFromSdp(offerSdp), iceServers).then((answerSdp) => {
      if (attempt.closed || peer.attempt !== attempt || this.closed) return;
      if (!attempt.open) attempt.stage = "open";
      const sent = this.sendSignal(peer, {
        v: 1,
        id,
        action: "answer",
        sdp: stripTcpHostCandidatesFromSdp(answerSdp)
      });
      if (!sent) {
        this.failAttempt(peer, attempt, "signal-oversized", true);
        return;
      }
      this.armPostAnswerNegotiationTimer(peer, attempt);
    }).catch((error) => {
      this.failAttempt(peer, attempt, isAgentNetRtcCapacityError(error) ? "runtime-capacity" : "accept-failed");
    });
  }
  createAttempt(peer, id) {
    const startedAt = this.now();
    const attempt = {
      id,
      session: null,
      startedAt,
      activatedAt: null,
      open: false,
      closed: false,
      offering: false,
      route: "direct",
      pairType: null,
      pairGeneration: null,
      icePolicyMode: "all",
      hasRelayTlsServers: false,
      postAnswerTimerArmed: false,
      networkEpoch: this.networkEpoch,
      verified: false,
      stage: this.options.role === "initiator" ? "offer" : "accept",
      verifySamplesCollected: 0,
      verifyBestRttMs: null,
      negotiationTimer: null,
      probeRetryTimer: null,
      activeEchoTimer: null,
      pingInterval: null,
      pingRetryTimer: null,
      pingTimeout: null,
      responderIdleTimer: null,
      pendingPings: /* @__PURE__ */ new Map(),
      lastPongAt: this.now(),
      probeStallSince: null,
      baselineRelayRttMs: null,
      recheckRouteMinSeq: null,
      consecutiveSlowPongs: 0,
      sendDroppedCount: 0,
      sendDropLastLoggedAt: Number.NEGATIVE_INFINITY
    };
    try {
      attempt.session = this.options.runtime.create(id, {
        open: (info) => {
          if (attempt.closed || peer.attempt !== attempt) return;
          attempt.open = true;
          attempt.stage = "verify";
          attempt.route = info?.route === "turn" ? "turn" : "direct";
          attempt.pairType = sanitizePairType(info?.pairType);
          attempt.pairGeneration = Number.isSafeInteger(info?.pairGeneration) ? info.pairGeneration : null;
          attempt.lastPongAt = this.now();
          if (this.options.role === "initiator") {
            this.sendPing(peer, attempt);
            attempt.probeRetryTimer = setInterval(() => {
              if (!attempt.closed && attempt.open && !attempt.verified) {
                this.sendPing(peer, attempt);
              }
            }, 500);
            unrefTimer2(attempt.probeRetryTimer);
          }
        },
        datagram: (frame) => {
          if (attempt.closed || peer.attempt !== attempt) return;
          this.handleDatagram(peer, attempt, frame);
        },
        routeChanged: (route, info) => {
          if (attempt.closed || peer.attempt !== attempt) return;
          const nextPairType = sanitizePairType(info?.pairType);
          if (nextPairType !== null) attempt.pairType = nextPairType;
          const nextPairGeneration = Number.isSafeInteger(info?.pairGeneration) ? info.pairGeneration : null;
          const normalized = route === "turn" ? "turn" : "direct";
          const pairChanged = nextPairGeneration !== null && nextPairGeneration !== attempt.pairGeneration;
          if (pairChanged) {
            attempt.pairGeneration = nextPairGeneration;
            peer.port.onRouteChanged?.(normalized, nextPairGeneration);
          }
          if (attempt.route === normalized && !pairChanged) return;
          attempt.route = normalized;
          this.resetPathProbes(attempt);
          if (!attempt.verified && attempt.open && this.options.role === "initiator") {
            this.sendPing(peer, attempt);
          }
          if (peer.active) {
            this.setPeerActive(peer, true, peer.rttMs, normalized);
            if (this.options.role === "initiator") {
              attempt.recheckRouteMinSeq = normalized === "turn" ? this.nextPingSeq + 1 : null;
              this.sendPing(peer, attempt);
            }
          }
        },
        closed: (reason) => {
          if (attempt.closed || peer.attempt !== attempt) return;
          this.failAttempt(peer, attempt, reason ?? "channel-closed", true);
        }
      });
    } catch (error) {
      attempt.closed = true;
      if (!this.isRuntimeAvailable() || error instanceof Error && error.message === "RTC_UNAVAILABLE") {
        return "unavailable";
      }
      return isAgentNetRtcCapacityError(error) ? "runtime-capacity" : "runtime-unavailable";
    }
    this.armNegotiationTimer(peer, attempt, this.negotiationTimeoutMs);
    return attempt;
  }
  postAnswerTimeoutMs(peer) {
    if (this.hasExplicitNegotiationTimeout) return this.negotiationTimeoutMs;
    const relayRtt = peer.port.relayRttMs();
    if (relayRtt !== null && Number.isFinite(relayRtt) && relayRtt > POST_ANSWER_HIGH_RTT_THRESHOLD_MS) {
      return Math.min(
        POST_ANSWER_MAX_TIMEOUT_MS,
        Math.round(this.negotiationTimeoutMs + (relayRtt - POST_ANSWER_HIGH_RTT_THRESHOLD_MS) * POST_ANSWER_RTT_MULTIPLIER)
      );
    }
    return this.negotiationTimeoutMs;
  }
  armNegotiationTimer(peer, attempt, timeoutMs) {
    if (attempt.negotiationTimer) {
      clearTimeout(attempt.negotiationTimer);
      attempt.negotiationTimer = null;
    }
    if (attempt.closed || attempt.verified) return;
    attempt.negotiationTimer = setTimeout(() => {
      if (!attempt.closed && !attempt.verified) {
        this.failAttempt(peer, attempt, "negotiation-timeout");
      }
    }, timeoutMs);
    unrefTimer2(attempt.negotiationTimer);
  }
  armPostAnswerNegotiationTimer(peer, attempt) {
    if (attempt.postAnswerTimerArmed || attempt.closed || attempt.verified) return;
    attempt.postAnswerTimerArmed = true;
    this.armNegotiationTimer(peer, attempt, this.postAnswerTimeoutMs(peer));
  }
  handleDatagram(peer, attempt, frame) {
    if (frame.byteLength < 1 || frame.byteLength > AGENT_NET_WEBRTC_MAX_DATAGRAM_BYTES) return;
    const kind = frame[0];
    if (kind === RTC_FRAME_DATAGRAM) {
      if (frame.byteLength < 2) return;
      if (this.options.role === "responder" && attempt.open && !peer.active && !peer.relayPreferred && !peer.port.isRelayPreferred?.()) {
        attempt.verified = true;
        peer.negotiationFailures = 0;
        peer.responderCooldownUntil = 0;
        if (peer.icePolicyMode === "relay-tls") {
          this.resetRelayTlsState(peer, false);
        }
        this.clearNegotiationTimers(attempt);
        this.setPeerActive(peer, true, peer.rttMs, attempt.route);
        this.armResponderWatchdog(peer, attempt);
        if (!attempt.closed && peer.attempt === attempt && peer.active) {
          this.options.onLog?.(
            "info",
            `agent-net webrtc(${attempt.route}) responder active peer=${peer.deviceId.slice(0, 8)}${attempt.pairType ? ` pair=${attempt.pairType}` : ""}`
          );
        }
      } else if (this.options.role === "responder" && peer.active) {
        this.armResponderWatchdog(peer, attempt);
      }
      peer.port.deliverDatagram(frame.subarray(1));
      return;
    }
    if (kind === RTC_FRAME_PING) {
      if (frame.byteLength !== 9) return;
      if (this.options.role === "responder" && peer.active) {
        this.armResponderWatchdog(peer, attempt);
      }
      try {
        attempt.session.send(encodeRtcPong(frame.subarray(1)));
      } catch {
        this.failAttempt(peer, attempt, "pong-send-failed");
      }
      return;
    }
    if (kind === RTC_FRAME_PONG) {
      if (frame.byteLength !== 9) return;
      const key2 = nonceKey(frame.subarray(1));
      const pending = attempt.pendingPings.get(key2);
      if (pending === void 0) return;
      for (const [nonce, probe] of attempt.pendingPings) {
        if (probe.seq <= pending.seq) attempt.pendingPings.delete(nonce);
      }
      const nowMs = this.now();
      const previousPongAt = attempt.lastPongAt;
      attempt.lastPongAt = nowMs;
      this.clearPingTimers(attempt);
      const rttMs = Math.max(1, Math.round(nowMs - pending.sentAt));
      if (!attempt.verified && this.options.role === "initiator") {
        if (peer.relayPreferred || peer.port.isRelayPreferred?.()) {
          attempt.verified = true;
          this.clearNegotiationTimers(attempt);
          this.sendActiveAdvisory(attempt, false);
          this.teardownAttempt(peer, attempt, true);
          return;
        }
        attempt.verifySamplesCollected += 1;
        const priorBest = nowMs - previousPongAt <= this.pingTimeoutMs ? attempt.verifyBestRttMs : null;
        const bestRttMs = priorBest === null ? rttMs : Math.min(priorBest, rttMs);
        attempt.verifyBestRttMs = bestRttMs;
        const baseline = peer.port.relayRttMs();
        attempt.baselineRelayRttMs = baseline;
        const directPreferred = peer.port.isDirectPreferred?.() === true;
        const limit = baseline === null ? Infinity : baseline + this.rttHysteresisMs;
        const needsConfirmation = this.verifySamples > 1 && bestRttMs > HIGH_RTT_CONFIRMATION_MS;
        const confirmed = !needsConfirmation || priorBest !== null && Math.max(priorBest, rttMs) <= limit;
        if (directPreferred && attempt.route === "direct" || confirmed && bestRttMs <= limit) {
          attempt.verified = true;
          attempt.pendingPings.clear();
          peer.negotiationFailures = 0;
          peer.slowerFailures = 0;
          peer.runtimeFailures = 0;
          peer.relayTlsFailures = 0;
          if (attempt.icePolicyMode === "all" && attempt.route === "direct" && peer.icePolicyMode === "relay-tls") {
            this.resetRelayTlsState(peer, false);
          }
          this.clearNegotiationTimers(attempt);
          attempt.activatedAt = nowMs;
          if (this.stableResetMs === 0) {
            peer.failures = 0;
            if (attempt.icePolicyMode === "all") peer.relayTlsFastRetryUsed = false;
          }
          this.setPeerActive(peer, true, bestRttMs, attempt.route);
          this.sendActiveAdvisory(attempt, true);
          this.startKeepalive(peer, attempt);
          this.options.onLog?.(
            "info",
            `agent-net webrtc(${attempt.route}) active peer=${peer.deviceId.slice(0, 8)} rtt=${bestRttMs}ms baselineRelay=${baseline === null ? "n/a" : `${Math.round(baseline)}ms`}${attempt.pairType ? ` pair=${attempt.pairType}` : ""}`
          );
          return;
        }
        if (attempt.verifySamplesCollected < this.verifySamples) {
          if (rttMs > limit) this.sendPing(peer, attempt);
          return;
        }
        attempt.verified = true;
        peer.negotiationFailures = 0;
        peer.responderCooldownUntil = 0;
        if (peer.icePolicyMode === "relay-tls") {
          this.resetRelayTlsState(peer, false);
        }
        this.clearNegotiationTimers(attempt);
        const reason = bestRttMs > limit ? "slower than relay" : "inconsistent rtt";
        const relayRtt = baseline === null ? "n/a" : `${Math.round(baseline)}ms`;
        this.options.onLog?.(
          "info",
          `agent-net webrtc(${attempt.route}) skipped (${reason}) peer=${peer.deviceId.slice(0, 8)} rtcRtt=${bestRttMs}ms relayRtt=${relayRtt} samples=${attempt.verifySamplesCollected}`
        );
        this.sendActiveAdvisory(attempt, false);
        this.teardownAttempt(peer, attempt, true);
        this.scheduleSlowerRetry(peer);
        return;
      }
      if (peer.active) {
        if (attempt.recheckRouteMinSeq !== null && pending.seq >= attempt.recheckRouteMinSeq && this.options.role === "initiator") {
          attempt.recheckRouteMinSeq = null;
          const baseline = attempt.baselineRelayRttMs;
          if (baseline !== null && rttMs > baseline + this.rttHysteresisMs && peer.port.isRelayAvailable?.() !== false) {
            this.options.onLog?.(
              "info",
              `agent-net webrtc(${attempt.route}) downgraded to relay after route change peer=${peer.deviceId.slice(0, 8)} rtcRtt=${rttMs}ms relayBaseline=${Math.round(baseline)}ms`
            );
            if (peer.icePolicyMode === "relay-tls") {
              this.resetRelayTlsState(peer, false);
            }
            this.sendActiveAdvisory(attempt, false);
            this.teardownAttempt(peer, attempt, true);
            this.scheduleSlowerRetry(peer);
            return;
          }
        }
        if (this.options.role === "initiator" && attempt.route === "direct" && !peer.directPreferred && peer.port.isDirectPreferred?.() !== true) {
          const baseline = attempt.baselineRelayRttMs;
          const degradedLimit = baseline === null ? Infinity : baseline + Math.max(this.degradedRttMarginMs, this.rttHysteresisMs);
          if (baseline !== null && rttMs > degradedLimit && peer.port.isRelayAvailable?.() !== false) {
            attempt.consecutiveSlowPongs += 1;
            if (attempt.consecutiveSlowPongs >= DEGRADED_RTT_CONSECUTIVE_PONGS) {
              this.options.onLog?.(
                "info",
                `agent-net webrtc(${attempt.route}) downgraded to relay after rtt degradation peer=${peer.deviceId.slice(0, 8)} rtcRtt=${rttMs}ms relayBaseline=${Math.round(baseline)}ms`
              );
              if (peer.icePolicyMode === "relay-tls") {
                this.resetRelayTlsState(peer, false);
              }
              this.sendActiveAdvisory(attempt, false);
              this.teardownAttempt(peer, attempt, true);
              this.scheduleSlowerRetry(peer);
              return;
            }
          } else {
            attempt.consecutiveSlowPongs = 0;
          }
        }
        if (this.options.role === "initiator" && attempt.activatedAt !== null && attempt.recheckRouteMinSeq === null && nowMs - attempt.activatedAt >= this.stableResetMs) {
          if (peer.failures > 0) peer.failures = 0;
          if (attempt.icePolicyMode === "all") peer.relayTlsFastRetryUsed = false;
        }
        peer.rttMs = rttMs;
      }
      return;
    }
    if (kind === RTC_FRAME_ACTIVE) {
      if (frame.byteLength !== 2) return;
      const active = frame[1] === 1 && !peer.relayPreferred && !peer.port.isRelayPreferred?.();
      if (this.options.role === "responder") {
        const wasActive = peer.active;
        const prevRoute = peer.route;
        attempt.verified = true;
        peer.negotiationFailures = 0;
        peer.responderCooldownUntil = 0;
        if (peer.icePolicyMode === "relay-tls") {
          this.resetRelayTlsState(peer, false);
        }
        this.clearNegotiationTimers(attempt);
        this.setPeerActive(peer, active, peer.rttMs, active ? attempt.route : null);
        if (active) {
          this.armResponderWatchdog(peer, attempt);
          if (!attempt.closed && peer.attempt === attempt && peer.active && (!wasActive || prevRoute !== attempt.route)) {
            this.options.onLog?.(
              "info",
              `agent-net webrtc(${attempt.route}) responder active peer=${peer.deviceId.slice(0, 8)}${attempt.pairType ? ` pair=${attempt.pairType}` : ""}`
            );
          }
        } else if (attempt.responderIdleTimer) {
          clearTimeout(attempt.responderIdleTimer);
          attempt.responderIdleTimer = null;
        }
      }
    }
  }
  sendActiveAdvisory(attempt, active) {
    try {
      attempt.session.send(encodeRtcActive(active));
    } catch {
    }
    if (active) {
      attempt.activeEchoTimer = setTimeout(() => {
        if (!attempt.closed && attempt.open) {
          try {
            attempt.session.send(encodeRtcActive(true));
          } catch {
          }
        }
      }, 150);
      unrefTimer2(attempt.activeEchoTimer);
    }
  }
  clearPingTimers(attempt) {
    attempt.probeStallSince = null;
    if (attempt.pingRetryTimer) {
      clearTimeout(attempt.pingRetryTimer);
      attempt.pingRetryTimer = null;
    }
    if (attempt.pingTimeout) {
      clearTimeout(attempt.pingTimeout);
      attempt.pingTimeout = null;
    }
  }
  resetPathProbes(attempt) {
    this.clearPingTimers(attempt);
    attempt.pendingPings.clear();
    attempt.consecutiveSlowPongs = 0;
    attempt.verifySamplesCollected = 0;
    attempt.verifyBestRttMs = null;
  }
  sendPing(peer, attempt) {
    if (attempt.closed || !attempt.open) return;
    const seq = ++this.nextPingSeq;
    const nonce = makePingNonce(seq);
    const key2 = nonceKey(nonce);
    if (attempt.pendingPings.size >= 8) {
      const oldest = attempt.pendingPings.keys().next().value;
      if (oldest !== void 0) attempt.pendingPings.delete(oldest);
    }
    const sentAt = this.now();
    attempt.pendingPings.set(key2, { sentAt, seq });
    try {
      const sent = attempt.session.send(encodeRtcPing(nonce));
      if (!sent) {
        attempt.pendingPings.delete(key2);
        if (attempt.verified) {
          attempt.probeStallSince ?? (attempt.probeStallSince = sentAt);
          if (sentAt - attempt.lastPongAt >= this.pingIntervalMs + this.pingTimeoutMs || sentAt - attempt.probeStallSince >= this.pingTimeoutMs) {
            this.failAttempt(peer, attempt, "ping-backpressure-stall");
            return;
          }
          if (!attempt.pingTimeout) {
            const stallAnchor = attempt.lastPongAt;
            attempt.pingTimeout = setTimeout(() => {
              attempt.pingTimeout = null;
              if (!attempt.closed && attempt.lastPongAt <= stallAnchor) {
                this.failAttempt(peer, attempt, "ping-backpressure-stall");
              }
            }, this.pingTimeoutMs);
            unrefTimer2(attempt.pingTimeout);
          }
        }
        return;
      }
    } catch {
      this.failAttempt(peer, attempt, "ping-send-failed");
      return;
    }
    if (attempt.verified && !attempt.pingTimeout) {
      const retryDelayMs = Math.max(10, Math.floor(this.pingTimeoutMs / 2));
      if (!attempt.pingRetryTimer && retryDelayMs < this.pingTimeoutMs) {
        attempt.pingRetryTimer = setTimeout(() => {
          attempt.pingRetryTimer = null;
          if (!attempt.closed && attempt.open && attempt.lastPongAt < sentAt) {
            this.sendPing(peer, attempt);
          }
        }, retryDelayMs);
        unrefTimer2(attempt.pingRetryTimer);
      }
      attempt.pingTimeout = setTimeout(() => {
        attempt.pingTimeout = null;
        if (attempt.pingRetryTimer) {
          clearTimeout(attempt.pingRetryTimer);
          attempt.pingRetryTimer = null;
        }
        if (!attempt.closed && attempt.lastPongAt < sentAt) {
          this.failAttempt(peer, attempt, "ping-timeout");
        }
      }, this.pingTimeoutMs);
      unrefTimer2(attempt.pingTimeout);
    }
  }
  startKeepalive(peer, attempt) {
    if (attempt.pingInterval) clearInterval(attempt.pingInterval);
    attempt.pingInterval = setInterval(() => {
      if (attempt.closed || peer.attempt !== attempt) return;
      this.sendPing(peer, attempt);
    }, this.pingIntervalMs);
    unrefTimer2(attempt.pingInterval);
  }
  armResponderWatchdog(peer, attempt) {
    if (attempt.responderIdleTimer) {
      clearTimeout(attempt.responderIdleTimer);
      attempt.responderIdleTimer = null;
    }
    if (attempt.closed || peer.attempt !== attempt || !peer.active) return;
    const idleTimeoutMs = this.pingIntervalMs * 2 + this.pingTimeoutMs;
    attempt.responderIdleTimer = setTimeout(() => {
      attempt.responderIdleTimer = null;
      if (!attempt.closed && peer.attempt === attempt && peer.active) {
        this.failAttempt(peer, attempt, "responder-idle-timeout");
      }
    }, idleTimeoutMs);
    unrefTimer2(attempt.responderIdleTimer);
  }
  clearNegotiationTimers(attempt) {
    if (attempt.negotiationTimer) {
      clearTimeout(attempt.negotiationTimer);
      attempt.negotiationTimer = null;
    }
    if (attempt.probeRetryTimer) {
      clearInterval(attempt.probeRetryTimer);
      attempt.probeRetryTimer = null;
    }
  }
  teardownAttempt(peer, attempt, notifyPeer, closeReason) {
    if (attempt.closed) return;
    attempt.closed = true;
    attempt.open = false;
    this.finishOffer(attempt);
    this.clearNegotiationTimers(attempt);
    if (attempt.activeEchoTimer) {
      clearTimeout(attempt.activeEchoTimer);
      attempt.activeEchoTimer = null;
    }
    if (attempt.pingInterval) {
      clearInterval(attempt.pingInterval);
      attempt.pingInterval = null;
    }
    this.clearPingTimers(attempt);
    attempt.pendingPings.clear();
    if (attempt.responderIdleTimer) {
      clearTimeout(attempt.responderIdleTimer);
      attempt.responderIdleTimer = null;
    }
    if (peer.attempt === attempt) peer.attempt = null;
    this.setPeerActive(peer, false, null, null);
    const closeStartedAt = this.now();
    try {
      attempt.session.close();
    } catch {
    }
    const closeElapsedMs = Math.max(0, Math.round(this.now() - closeStartedAt));
    if (closeElapsedMs >= SLOW_WEBRTC_CLOSE_MS) {
      this.options.onLog?.(
        "warn",
        `agent-net webrtc slow close peer=${peer.deviceId.slice(0, 8)} elapsedMs=${closeElapsedMs}`
      );
    }
    if (notifyPeer) {
      this.sendSignal(peer, { v: 1, id: attempt.id, action: "close", ...closeReason ? { reason: closeReason } : {} });
    }
  }
  computeFailureRetryDelayMs(failures, reason) {
    let effectiveFailures = Math.max(1, failures);
    if (reason === "peer-closed" && failures >= 2) {
      effectiveFailures = failures + 2;
    } else if (reason === "negotiation-timeout" && failures >= 2) {
      const nat = this.options.natProfile?.();
      if (nat && (nat.natMapping === "symmetric" || nat.natMapping === "multi-egress") && nat.portPreserving === false) {
        effectiveFailures = failures + 2;
      }
    }
    return Math.min(this.retryMaxMs, this.retryBaseMs * 2 ** Math.min(effectiveFailures - 1, 20));
  }
  jitterLongRetry(delayMs) {
    return delayMs > INITIAL_RETRY_MAX_MS ? Math.floor(delayMs * (0.9 + Math.random() * 0.1)) : delayMs;
  }
  logRetry(peer, reason, failures, delayMs) {
    const cause = /^[a-z-]{1,40}$/.test(reason) ? reason : "runtime-closed";
    this.options.onLog?.(
      "info",
      `agent-net webrtc retry scheduled peer=${peer.deviceId.slice(0, 8)} reason=${cause} failures=${failures} delayMs=${delayMs}`
    );
  }
  computeRuntimeRetryDelayMs(runtimeFailures) {
    return Math.min(INITIAL_RETRY_MAX_MS, this.computeFailureRetryDelayMs(runtimeFailures, ""));
  }
  computeSlowerRetryDelayMs(slowerFailures) {
    const cap = Math.max(this.slowerRetryMs, this.retryMaxMs);
    return Math.min(cap, this.slowerRetryMs * 2 ** Math.min(slowerFailures - 1, 20));
  }
  scheduleSlowerRetry(peer) {
    peer.failures = 0;
    peer.runtimeFailures = 0;
    peer.slowerFailures += 1;
    const delay = this.jitterLongRetry(this.computeSlowerRetryDelayMs(peer.slowerFailures));
    this.logRetry(peer, "slower-than-relay", peer.slowerFailures, delay);
    this.scheduleRetry(peer, delay);
  }
  scheduleFailureRetry(peer, reason) {
    if (this.options.role === "initiator" && !this.closed && this.peers.get(peer.deviceId) === peer && peer.capable && peer.peerResponds && !peer.relayPreferred && !peer.port.isRelayPreferred?.() && !peer.port.isDirectUdp?.()) {
      const runtimeLimited = isRuntimeFailureReason(reason);
      if (runtimeLimited) {
        peer.runtimeFailures += 1;
      } else {
        peer.failures += 1;
        peer.runtimeFailures = 0;
      }
      const failures = runtimeLimited ? peer.runtimeFailures : peer.failures;
      const delay = runtimeLimited ? this.computeRuntimeRetryDelayMs(failures) : this.jitterLongRetry(this.computeFailureRetryDelayMs(failures, reason));
      this.logRetry(peer, reason, failures, delay);
      this.scheduleRetry(peer, delay);
    }
  }
  logNegotiationFailure(peer, reason, elapsedMs, attempt, nextPolicy) {
    peer.negotiationFailures += 1;
    const count = peer.negotiationFailures;
    if (this.options.role === "responder" && count >= 5) {
      const cooldownMs = Math.min(6e4, 2e3 * 2 ** Math.min(count - 5, 5));
      peer.responderCooldownUntil = this.now() + cooldownMs;
    }
    if (count <= 3 || count % 5 === 0) {
      const policySuffix = nextPolicy ? ` nextPolicy=${nextPolicy}` : "";
      this.options.onLog?.(
        "warn",
        `agent-net webrtc negotiation failed peer=${peer.deviceId.slice(0, 8)} role=${this.options.role} reason=${reason} elapsedMs=${elapsedMs} failures=${count} stage=${attempt?.stage ?? "create"} samples=${attempt?.verifySamplesCollected ?? 0}${policySuffix}`
      );
    }
  }
  failAttempt(peer, attempt, reason, notifyPeer = true) {
    if (attempt.closed) return;
    const wasActive = peer.active;
    const wasOpen = attempt.open;
    const elapsedMs = Math.max(0, Math.round(this.now() - attempt.startedAt));
    const suspended = reason === "suspended" || !this.isRuntimeAvailable();
    const capacityDecline = this.options.role === "responder" && !attempt.open && reason === "runtime-capacity";
    this.teardownAttempt(peer, attempt, notifyPeer, capacityDecline ? "capacity" : void 0);
    if (suspended) {
      if (this.isRuntimeAvailable() || this.offAvailability === null) {
        this.scheduleFailureRetry(peer, "runtime-unavailable");
      }
      return;
    }
    if (wasActive) {
      this.options.onLog?.("warn", `agent-net webrtc fallback to relay peer=${peer.deviceId.slice(0, 8)} reason=${reason}`);
    } else if (!isRuntimeFailureReason(reason)) {
      let switchedToRelayTls = false;
      const sameNetworkEpoch = attempt.networkEpoch === this.networkEpoch;
      if (this.options.role === "initiator" && !sameNetworkEpoch) {
        if (!this.closed && this.peers.get(peer.deviceId) === peer && peer.capable && peer.peerResponds && !peer.relayPreferred && !peer.port.isRelayPreferred?.() && !peer.port.isDirectUdp?.()) {
          this.scheduleRetry(peer, 0);
        }
        return;
      }
      if (this.options.role === "initiator") {
        if (attempt.icePolicyMode === "all") {
          const isPostAnswerConnectFailure = attempt.stage === "open" && !wasOpen || attempt.stage === "verify" && attempt.verifySamplesCollected === 0;
          const isBlackholeLikeReason = reason === "negotiation-timeout" || reason === "network-failed" || reason === "peer-closed" || reason === "channel-closed";
          if (this.options.runtime.supportsIceTransportPolicy === true && attempt.hasRelayTlsServers && isPostAnswerConnectFailure && isBlackholeLikeReason && !peer.directPreferred && peer.port.isDirectPreferred?.() !== true) {
            peer.icePolicyMode = "relay-tls";
            peer.relayTlsUntil = this.now() + RELAY_TLS_STICKY_MS;
            peer.relayTlsFailures = 0;
            switchedToRelayTls = true;
          }
        } else {
          peer.relayTlsFailures += 1;
          if (peer.relayTlsFailures >= RELAY_TLS_MAX_CONSECUTIVE_FAILURES) {
            this.resetRelayTlsState(peer, false);
          }
        }
      }
      this.logNegotiationFailure(peer, reason, elapsedMs, attempt, switchedToRelayTls ? "relay-tls" : void 0);
      if (switchedToRelayTls && !peer.relayTlsFastRetryUsed && peer.failures === 0 && !this.closed && this.peers.get(peer.deviceId) === peer && peer.capable && peer.peerResponds && !peer.relayPreferred && !peer.port.isRelayPreferred?.() && !peer.port.isDirectUdp?.()) {
        peer.relayTlsFastRetryUsed = true;
        this.scheduleRetry(peer, Math.min(this.retryBaseMs, RELAY_TLS_FAST_RETRY_MS));
        return;
      }
    }
    this.scheduleFailureRetry(peer, reason);
  }
  scheduleRetry(peer, delayMs, staggered = false) {
    if (this.closed) return;
    const retryAt = this.now() + delayMs;
    if (peer.retryTimer) {
      if (staggered || peer.retryAt !== null && peer.retryAt >= retryAt) return;
      clearTimeout(peer.retryTimer);
      peer.retryTimer = null;
    }
    if (!staggered) {
      peer.retryAt = retryAt;
    }
    peer.retryTimer = setTimeout(() => {
      peer.retryTimer = null;
      if (!staggered) {
        peer.retryAt = null;
      }
      if (!this.closed && this.peers.get(peer.deviceId) === peer && !peer.attempt && peer.capable && peer.peerResponds && !peer.relayPreferred && !peer.port.isRelayPreferred?.()) {
        this.startOffer(peer, staggered);
      }
    }, delayMs);
    unrefTimer2(peer.retryTimer);
  }
  cleanupPeer(peer, notifyPeer) {
    if (peer.retryTimer) {
      clearTimeout(peer.retryTimer);
      peer.retryTimer = null;
    }
    peer.retryAt = null;
    if (peer.attempt) {
      this.teardownAttempt(peer, peer.attempt, notifyPeer);
    } else {
      this.setPeerActive(peer, false, null, null);
    }
  }
  sendSignal(peer, signal) {
    if ((signal.action === "offer" || signal.action === "answer") && signal.sdp.length > AGENT_NET_WEBRTC_MAX_SDP_BYTES) {
      this.options.onLog?.(
        "warn",
        `agent-net webrtc signaling sdp oversized peer=${peer.deviceId.slice(0, 8)} action=${signal.action} len=${signal.sdp.length}`
      );
      return false;
    }
    const payload = { rtcSignal: signal };
    const encodedBytes = textEncoder.encode(`${JSON.stringify(payload)}
`).byteLength;
    if (encodedBytes > MAX_OUTBOUND_SIGNAL_LINE_BYTES) {
      this.options.onLog?.(
        "warn",
        `agent-net webrtc signaling line oversized peer=${peer.deviceId.slice(0, 8)} action=${signal.action} bytes=${encodedBytes}`
      );
      return false;
    }
    try {
      peer.port.sendControl(payload);
      return true;
    } catch {
      return false;
    }
  }
};

// ../../packages/agent-net/src/nativeTransport.ts
function encodeNativeIo(header, parts = []) {
  const json = utf8(JSON.stringify(header));
  let size = 4 + json.length;
  for (const part of parts) size += part.length;
  const frame = new Uint8Array(size);
  new DataView(frame.buffer).setUint32(0, json.length, true);
  frame.set(json, 4);
  let offset = 4 + json.length;
  for (const part of parts) {
    frame.set(part, offset);
    offset += part.length;
  }
  return frame;
}
function decodeNativeIo(frame) {
  if (frame.length < 4) throw new Error("INVALID_NATIVE_IO");
  const length = new DataView(frame.buffer, frame.byteOffset, frame.byteLength).getUint32(0, true);
  if (4 + length > frame.length) throw new Error("INVALID_NATIVE_IO");
  const response = JSON.parse(decodeUtf8(frame.subarray(4, 4 + length)));
  if (!response.ok) throw new Error(response.code || "AGENT_NET_NATIVE_COMMAND_FAILED");
  return { value: response.value, payload: frame.subarray(4 + length) };
}
function readPoll(wire, payload) {
  let cursor = 0;
  const bytes = (item) => {
    if (!payload) return fromBase64Url(item.data ?? "");
    const length = item.len;
    if (typeof length !== "number" || !Number.isInteger(length) || length < 0 || cursor + length > payload.length) throw new Error("INVALID_NATIVE_IO");
    cursor += length;
    return payload.subarray(cursor - length, cursor);
  };
  const packets = wire.packets.map((packet) => ({ link: packet.link, data: bytes(packet) }));
  const connections = wire.connections.map((state) => ({ ...state, data: state.data.map((chunk) => ({ stream: chunk.stream, data: bytes(chunk) })) }));
  if (payload && cursor !== payload.length) throw new Error("INVALID_NATIVE_IO");
  return { ...wire, packets, connections };
}
var SUSPENSION_REASONS = /* @__PURE__ */ new Set(["data-silence", "request-timeouts", "unacked-sends", "probe-failed"]);
var REBIND_REASONS = /* @__PURE__ */ new Set(["network-changed", "send-errors", "udp-blackhole"]);
function readRebindReason(value) {
  return typeof value === "string" && REBIND_REASONS.has(value) ? value : null;
}
function readRoute(value) {
  if (!value || typeof value !== "object") return null;
  const route = value;
  const rttMs = typeof route.rttMs === "number" && Number.isFinite(route.rttMs) && route.rttMs >= 0 ? route.rttMs : null;
  const suspension = route.udpSuspension;
  const udpSuspension = suspension && SUSPENSION_REASONS.has(suspension.reason) && typeof suspension.cooldownMs === "number" ? { reason: suspension.reason, cooldownMs: suspension.cooldownMs } : void 0;
  return route.via === "udp" ? { via: "udp", rttMs } : { via: "websocket", rttMs: null, ...udpSuspension ? { udpSuspension } : {} };
}
function interfaceAddressKey(item) {
  return typeof item === "string" ? item : `${item.interfaceName ?? ""}|${item.address}`;
}
function sameLocalAddresses(a2, b) {
  if (a2.length !== b.length) return false;
  for (let i = 0; i < a2.length; i++) {
    const left = a2[i];
    const right = b[i];
    if (typeof left === "string" || typeof right === "string") {
      if (left !== right) return false;
      continue;
    }
    if (left.address !== right.address || (left.interfaceName ?? "") !== (right.interfaceName ?? "") || (left.netmask ?? "") !== (right.netmask ?? "")) return false;
  }
  return true;
}
var MAX_PENDING = 16 * 1024 * 1024;
var NATIVE_REPROBE_MS = 1e4;
var MAX_STUN_SERVERS = 4;
var UDP_SERVER_REFRESH_MS = 5 * 6e4;
var DATA = 68;
var CONTROL = 67;
var LANE_BY_KIND = new Map(Object.entries(SESSION_LANE_KINDS).map(([lane, kind]) => [kind, lane]));
var MAX_NATIVE_BODIES = 32;
var WRITES_PER_STREAM = 8;
var WRITE_CHUNK = 65536;
var FAST_POLL_MS = 8;
var IDLE_POLL_MS = 50;
var ACTIVE_WINDOW_MS = 1e3;
var IDLE_WAIT_MS = 250;
var IDLE_FULL_POLL_MS = 1e3;
var QUIET_WAIT_MS = 1e3;
var QUIET_FULL_POLL_MS = 5e3;
var ADMISSION_RECHECK_MS = 1e3;
var MAX_IO_BYTES = 1024 * 1024;
var MAX_IO_WRITES = 512;
var MAX_RELAYED = 512;
var RELAY_UDP_DIAL_WAIT_MS = 200;
var WEBRTC_DIRECT_STREAM_STALL_MS = 2500;
var WEBRTC_SEND_PACKET_SIZE = 1100;
var now = () => performance.now();
var NativeTransport = class _NativeTransport {
  constructor(engine, options, identity, addresses, readAddresses, enhanced) {
    __publicField(this, "engine", engine);
    __publicField(this, "options", options);
    __publicField(this, "identity", identity);
    __publicField(this, "readAddresses", readAddresses);
    __publicField(this, "enhanced", enhanced);
    __publicField(this, "id");
    __publicField(this, "dial");
    __publicField(this, "closed", false);
    __publicField(this, "timer", null);
    __publicField(this, "timerDelay", 0);
    __publicField(this, "activeUntil", now() + ACTIVE_WINDOW_MS);
    __publicField(this, "waits", false);
    __publicField(this, "binary");
    __publicField(this, "bodies");
    __publicField(this, "resting", false);
    __publicField(this, "parked", []);
    __publicField(this, "relayed", []);
    __publicField(this, "mustRead", true);
    __publicField(this, "polling", false);
    __publicField(this, "again", false);
    __publicField(this, "waitRound", 0);
    __publicField(this, "polledAt", 0);
    __publicField(this, "wokeAt", Number.NEGATIVE_INFINITY);
    __publicField(this, "mirroredVersion");
    __publicField(this, "admissionAt", Number.NEGATIVE_INFINITY);
    __publicField(this, "channels", /* @__PURE__ */ new Map());
    __publicField(this, "waiting", /* @__PURE__ */ new Map());
    __publicField(this, "remoteKeys", /* @__PURE__ */ new Map());
    __publicField(this, "links", /* @__PURE__ */ new Map());
    __publicField(this, "deviceForLink", /* @__PURE__ */ new Map());
    __publicField(this, "lastAdmission", "");
    __publicField(this, "nextLink", 0);
    __publicField(this, "pendingBytes", 0);
    __publicField(this, "features");
    __publicField(this, "localAddresses");
    __publicField(this, "lastNonemptyLocalAddresses");
    __publicField(this, "mapped", []);
    __publicField(this, "stunObservations", null);
    __publicField(this, "portMapped", null);
    __publicField(this, "portMapper", null);
    __publicField(this, "portMapPort", null);
    __publicField(this, "lastLoggedDiagnostics", "");
    __publicField(this, "candidateList", []);
    __publicField(this, "relayCredentials");
    __publicField(this, "relaySyncedServer");
    __publicField(this, "relayUdpUp", false);
    __publicField(this, "relayUdpPreferAlternate", false);
    __publicField(this, "relayUdpFor", null);
    __publicField(this, "relayUdpSince", now());
    __publicField(this, "relayUdpWaiters", []);
    __publicField(this, "relayUdpServer");
    __publicField(this, "relayUdpName");
    __publicField(this, "stunServers");
    __publicField(this, "stunGeneration", 0);
    __publicField(this, "udpRefresh", null);
    __publicField(this, "route", null);
    __publicField(this, "lastRebindGen", 0);
    __publicField(this, "pathGeneration", 0);
    __publicField(this, "nativeMigration", null);
    __publicField(this, "addressRefreshGeneration", 0);
    __publicField(this, "pendingNetworkChangeNotify", false);
    __publicField(this, "webrtcOverlay");
    __publicField(this, "webrtcRevision", 0);
    __publicField(this, "mirroredWebRtcRevision", 0);
    __publicField(this, "admittedKeyCache", /* @__PURE__ */ new Map());
    this.id = keyHex(identity.transportKey);
    this.dial = identity.udpPort ? { udp: { address: "0.0.0.0", port: identity.udpPort } } : {};
    this.features = new Set(Array.isArray(identity.features) ? identity.features : []);
    this.waits = enhanced && this.features.has("native-wait") && typeof engine.wait === "function";
    this.binary = enhanced && this.features.has("binary-io") && typeof engine.io === "function";
    this.bodies = enhanced && this.features.has("probe-grants");
    const canUseRelayUdp = options.relayUdpServer || this.features.has("relay-udp-v2") && identity.udpPort && options.relay?.udpCredentials;
    const canRouteWebRtc = !enhanced || !canUseRelayUdp || this.features.has("relay-udp-outbound-control");
    this.webrtcOverlay = options.webrtcRuntime && canRouteWebRtc ? new AgentNetWebRtcOverlay({
      runtime: options.webrtcRuntime,
      role: options.webrtcRole ?? "responder",
      retryMemory: options.webrtcRetryMemory,
      natProfile: () => this.diagnostics(),
      onLog: options.onLog
    }) : null;
    const hasUdpResolver = Boolean(options.resolveUdpServer || options.resolveUdpServerCandidates);
    this.relayUdpServer = hasUdpResolver ? void 0 : options.relayUdpServer;
    this.relayUdpName = options.relayUdpServer;
    this.stunServers = (options.stunServers ?? []).slice(0, MAX_STUN_SERVERS);
    this.localAddresses = addresses;
    this.lastNonemptyLocalAddresses = [...new Set(addresses.map(interfaceAddressKey))];
    if (enhanced && identity.udpPort && !options.publicCandidatesOnly && options.createPortMap) {
      this.portMapper = options.createPortMap((mapping) => {
        if (this.closed) return;
        this.portMapped = mapping;
        this.updateCandidates();
      });
    }
    this.candidateList = this.computeCandidates();
    options.relay?.uplink.onDatagram((deviceId, bytes) => {
      this.deliverLinkDatagram(deviceId, bytes);
    });
  }
  deliverLinkDatagram(deviceId, bytes) {
    if (this.closed) return;
    const link = this.links.get(deviceId);
    if (!link) return;
    if (this.binary) {
      if (this.relayed.length >= MAX_RELAYED) this.relayed.shift();
      this.relayed.push({ link, bytes });
    } else void this.call({ op: "datagram", from: { link }, data: toBase64Url(bytes) }).catch(() => void 0);
    this.wake();
  }
  relayIdFor(remoteId) {
    return this.options.relayIdOf?.(remoteId);
  }
  noteWebRtcStateChanged() {
    this.webrtcRevision += 1;
    this.wake();
  }
  static async create(engine, options, addresses = [], enhanced = true) {
    if (!options.admittedPeers) throw new Error("NATIVE_PEER_LIST_REQUIRED");
    try {
      const identity = await engine.command({ op: "identity" });
      const read = typeof addresses === "function" ? addresses : null;
      const initial = typeof addresses === "function" ? await addresses().catch(() => []) : addresses;
      const transport = new _NativeTransport(engine, options, identity, initial, enhanced ? read : null, enhanced);
      await transport.synchronizeAdmission();
      if (options.resolveUdpServer || options.resolveUdpServerCandidates) void transport.resolveUdpServers();
      else await transport.startStun(transport.stunServers);
      if (identity.udpPort) transport.refreshPortMap(identity.udpPort, true);
      if (transport.waits) transport.drive();
      else transport.schedule();
      return transport;
    } catch (error) {
      await engine.destroy().catch(() => void 0);
      throw error;
    }
  }
  async call(command) {
    if (this.closed) throw new Error("NATIVE_TRANSPORT_CLOSED");
    this.engine.assertCurrent?.();
    const result = await this.engine.command(command);
    this.engine.assertCurrent?.();
    if (this.closed) throw new Error("NATIVE_TRANSPORT_CLOSED");
    return result;
  }
  supports(feature) {
    return this.features.has(feature);
  }
  get relayOverUdp() {
    return this.relayUdpUp;
  }
  candidates() {
    return this.candidateList;
  }
  get publicOnly() {
    return this.options.publicCandidatesOnly === true;
  }
  linkOf(remoteId) {
    const deviceId = this.options.relayIdOf?.(remoteId);
    return deviceId && this.links.get(deviceId) || null;
  }
  refreshPortMap(port, force = false) {
    if (!port || !this.portMapper) return false;
    const portChanged = this.portMapPort !== port;
    if (!force && !portChanged) return false;
    this.portMapPort = port;
    const cleared = portChanged && this.portMapped !== null;
    if (portChanged) this.portMapped = null;
    this.portMapper.refresh(port);
    return cleared;
  }
  logPeerRelayDiagnostics(remoteId, info) {
    if (!this.options.onLog) return;
    const peer = this.options.relayIdOf?.(remoteId) ?? remoteId;
    const local = this.diagnostics();
    this.options.onLog("info", formatPeerRelayDiagnosticsLog({
      peer,
      reason: info.reason,
      peerPublicCandidates: info.peerPublicCandidates,
      peerLocalCandidates: info.peerLocalCandidates,
      localPublicCandidates: local.publicCandidates,
      localLocalCandidates: local.localCandidates,
      directRttMs: info.directRttMs,
      relayRttMs: info.relayRttMs
    }));
  }
  logPeerRouteEvent(remoteId, event) {
    if (!this.options.onLog) return;
    this.options.onLog("info", formatPeerRouteEventLog(this.options.relayIdOf?.(remoteId) ?? remoteId, event));
  }
  localNetworkInfo() {
    return {
      interfaces: this.localAddresses.map((item) => typeof item === "string" ? { address: item } : {
        address: item.address,
        ...item.interfaceName ? { interfaceName: item.interfaceName } : {},
        ...item.netmask ? { netmask: item.netmask } : {}
      }),
      ...this.options.hasRoute ? { hasRoute: this.options.hasRoute } : {},
      ...this.options.routes ? { routes: this.options.routes } : {}
    };
  }
  computeCandidates() {
    const port = this.identity.udpPort;
    const portV6 = typeof this.identity.udpPortV6 === "number" && this.identity.udpPortV6 > 0 ? this.identity.udpPortV6 : null;
    if (!port && !portV6) return [];
    const found = [];
    for (const item of this.localAddresses) {
      const { address, interfaceName = "" } = typeof item === "string" ? { address: item, interfaceName: "" } : item;
      const v6 = address.includes(":");
      const localPort = v6 ? portV6 : port;
      if (localPort && (!v6 || isUsableIpv6Candidate(address))) found.push({ address, port: localPort, interfaceName });
    }
    if (this.enhanced) {
      found.push(...this.mapped);
      if (this.portMapped) found.push(this.portMapped);
    }
    return normalizeCandidates(found, this.publicOnly);
  }
  canProbe({ address }) {
    return Boolean(address.includes(":") ? this.identity.udpPortV6 : this.identity.udpPort) && (!this.publicOnly || !isPrivate(address));
  }
  diagnostics() {
    const observations = this.stunObservations ?? this.mapped;
    const { natMapping, portPreserving } = classifyNatMapping(observations, this.identity.udpPort, this.identity.udpPortV6);
    let localCandidates = 0;
    let publicCandidates = 0;
    for (const candidate of this.candidateList) {
      if (isPrivate(candidate.address)) localCandidates += 1;
      else publicCandidates += 1;
    }
    return {
      natMapping,
      portPreserving,
      stunResponses: observations.length,
      portMapped: this.portMapped?.protocol ?? null,
      localCandidates,
      publicCandidates
    };
  }
  maybeLogDiagnostics() {
    const hasStun = (this.stunObservations ?? this.mapped).length > 0;
    if (!this.options.onLog || !hasStun && !this.portMapped) return;
    const snapshot = this.diagnostics();
    const line = formatTransportDiagnosticsLog(snapshot);
    if (line === this.lastLoggedDiagnostics) return;
    this.lastLoggedDiagnostics = line;
    const level = snapshot.natMapping === "symmetric" || snapshot.natMapping === "multi-egress" ? "warn" : "info";
    this.options.onLog(level, line);
  }
  updateCandidates() {
    const next = this.computeCandidates();
    if (JSON.stringify(next) !== JSON.stringify(this.candidateList)) {
      this.candidateList = next;
      for (const channel of this.channels.values()) channel.announceCandidates();
    }
    this.maybeLogDiagnostics();
  }
  async configureUdpServer(server2, extraStunServers = []) {
    if (this.closed || !this.enhanced) return;
    const sameName = this.relayUdpName === server2;
    this.relayUdpName = server2;
    const candidates = await this.resolveUdpServerCandidates(server2);
    if (this.closed) return;
    const next = selectRelayServerAddress(sameName ? this.relayUdpServer ?? null : null, candidates, false) ?? server2;
    if (!sameName || next !== this.relayUdpServer) this.relayUdpPreferAlternate = false;
    this.relayUdpServer = next;
    this.wake();
    await this.configureStunServers([this.relayUdpServer, ...extraStunServers]);
  }
  async configureStunServers(servers) {
    if (this.closed || !this.enhanced) return;
    const unique = [...new Set(servers.map((s) => s.trim()).filter(Boolean))].slice(0, MAX_STUN_SERVERS);
    if (!unique.length) return;
    const generation = ++this.stunGeneration;
    const resolved = this.options.resolveUdpServer || this.options.resolveUdpServerCandidates ? await Promise.all(unique.map((server2) => this.resolveUdpServer(server2))) : unique;
    if (this.closed || generation !== this.stunGeneration) return;
    this.stunServers = [...new Set(resolved)].slice(0, MAX_STUN_SERVERS);
    await this.startStun(this.stunServers);
  }
  async resolveUdpServers() {
    if (!this.options.resolveUdpServer && !this.options.resolveUdpServerCandidates) return;
    const generation = this.stunGeneration;
    const [relayCandidates, stun] = await Promise.all([
      this.relayUdpName ? this.resolveUdpServerCandidates(this.relayUdpName) : void 0,
      Promise.all(this.stunServers.map((server2) => this.resolveUdpServer(server2)))
    ]);
    if (this.closed) return;
    const relay = relayCandidates ? selectRelayServerAddress(this.relayUdpServer ?? null, relayCandidates, false) ?? void 0 : void 0;
    this.relayUdpServer ?? (this.relayUdpServer = relay);
    this.wake();
    if (generation === this.stunGeneration) {
      this.stunServers = stun;
      await this.startStun(this.stunServers);
    }
    if (!this.udpRefresh && this.relayUdpName && !this.closed) {
      this.udpRefresh = setInterval(() => {
        void this.refreshUdpServer(false);
      }, UDP_SERVER_REFRESH_MS);
      this.udpRefresh.unref?.();
    }
  }
  async resolveUdpServer(server2) {
    if (this.options.resolveUdpServer) {
      return this.options.resolveUdpServer(server2).catch(() => server2);
    }
    if (this.options.resolveUdpServerCandidates) {
      const candidates = await this.resolveUdpServerCandidates(server2);
      return candidates[0] ?? server2;
    }
    return server2;
  }
  async resolveUdpServerCandidates(server2) {
    const resolveAll = this.options.resolveUdpServerCandidates;
    if (resolveAll) {
      const raw = await resolveAll(server2).catch(() => []);
      const unique = [...new Set(raw.map((entry) => entry.trim()).filter(Boolean))];
      if (unique.length > 0) return unique;
      return this.options.resolveUdpServer ? [await this.options.resolveUdpServer(server2).catch(() => server2)] : [server2];
    }
    return [await this.resolveUdpServer(server2)];
  }
  async refreshUdpServer(networkChange = false) {
    if (this.closed || !this.relayUdpName || !this.options.resolveUdpServer && !this.options.resolveUdpServerCandidates) return;
    let next;
    if (this.options.resolveUdpServerCandidates) {
      const candidates = await this.resolveUdpServerCandidates(this.relayUdpName);
      if (this.closed) return;
      if (!networkChange && this.relayUdpUp && this.relayUdpServer && candidates.length === 1) return;
      const staleDown = !this.relayUdpUp && this.relayCredentials !== null && now() - this.relayUdpSince >= RELAY_UDP_DIAL_WAIT_MS;
      const preferAlternate = !this.relayUdpUp && (this.relayUdpPreferAlternate || staleDown);
      next = selectRelayServerAddress(this.relayUdpServer ?? null, candidates, preferAlternate);
    } else {
      if (!networkChange && this.relayUdpUp && this.relayUdpServer) return;
      next = await this.resolveUdpServer(this.relayUdpName);
    }
    if (this.closed || !next || next === this.relayUdpServer) return;
    const previous = this.relayUdpServer;
    this.relayUdpServer = next;
    this.relayUdpPreferAlternate = false;
    this.relayUdpSince = now();
    this.wake();
    const stun = [next, ...this.stunServers.filter((server2) => server2 !== previous && server2 !== next)].slice(0, MAX_STUN_SERVERS);
    this.stunServers = stun;
    await this.startStun(stun);
  }
  async startStun(servers = this.stunServers) {
    if (!servers.length || !this.identity.udpPort || !this.supports("stun")) return;
    await this.call({ op: "stun", servers }).catch(() => void 0);
  }
  canSyncRelayUdp() {
    return Boolean(
      this.relayUdpServer && this.options.relay?.udpCredentials && this.identity.udpPort && this.supports("relay-udp-v2") && (!this.options.relay.guest || this.supports("relay-udp-outbound-control"))
    );
  }
  async synchronizeRelayUdp() {
    if (!this.canSyncRelayUdp()) return;
    const server2 = this.relayUdpServer, read = this.options.relay.udpCredentials;
    const credentials = read() ?? null;
    this.noteRelayCredentials(credentials);
    if (credentials === this.relayCredentials && server2 === this.relaySyncedServer) return;
    this.relayCredentials = credentials;
    this.relaySyncedServer = server2;
    await this.call({ op: "relayUdp", server: server2, ...credentials ? { session: toBase64Url(credentials.session), key: toBase64Url(credentials.key), ...credentials.probe === true ? { probe: true } : {} } : { session: null } });
  }
  noteRelayCredentials(credentials) {
    if (credentials === this.relayUdpFor) return;
    this.relayUdpFor = credentials;
    this.relayUdpUp = false;
    this.relayUdpSince = now();
  }
  relayUdpSettled() {
    const credentials = this.options.relay?.udpCredentials?.() ?? null;
    if (!credentials || this.closed || !this.enhanced || !this.canSyncRelayUdp()) return Promise.resolve();
    this.noteRelayCredentials(credentials);
    const remaining = this.relayUdpSince + RELAY_UDP_DIAL_WAIT_MS - now();
    if (this.relayUdpUp || remaining <= 0) return Promise.resolve();
    return new Promise((resolve) => {
      const done = () => {
        clearTimeout(timer);
        this.relayUdpWaiters = this.relayUdpWaiters.filter((waiter) => waiter !== done);
        resolve();
      };
      const timer = setTimeout(done, remaining);
      this.relayUdpWaiters.push(done);
      this.wake();
    });
  }
  linkFor(deviceId) {
    const existing = this.links.get(deviceId);
    if (existing) return existing;
    if (this.links.size >= 4096) throw new Error("NATIVE_PEER_ADDRESS_LIMIT");
    const link = ++this.nextLink;
    this.links.set(deviceId, link);
    this.deviceForLink.set(link, deviceId);
    return link;
  }
  encodedAdmittedKey(peerId) {
    const cached = this.admittedKeyCache.get(peerId);
    if (cached) return cached;
    const key2 = new Uint8Array(32);
    for (let i = 0; i < 32; i++) key2[i] = parseInt(peerId.slice(i * 2, i * 2 + 2), 16);
    const encoded = toBase64Url(key2);
    if (this.admittedKeyCache.size >= 512) {
      const oldest = this.admittedKeyCache.keys().next().value;
      if (oldest !== void 0) this.admittedKeyCache.delete(oldest);
    }
    this.admittedKeyCache.set(peerId, encoded);
    return encoded;
  }
  async synchronizeAdmission() {
    const version = this.options.admissionVersion?.();
    const rtcRev = this.webrtcRevision;
    const entries = this.options.admittedPeers().map((peer) => {
      if (!/^[a-f0-9]{64}$/.test(peer.id) || !this.options.admit(peer.id)) throw new Error("INVALID_NATIVE_PEER");
      const guest = this.options.relay?.guest;
      const suppressOutboundRelayUdp = this.webrtcOverlay?.isActive(peer.relayId) === true || !!guest && guest.hostDeviceId !== peer.relayId && this.enhanced && this.supports("relay-udp-outbound-control");
      return {
        key: this.encodedAdmittedKey(peer.id),
        link: this.linkFor(peer.relayId),
        ...this.enhanced ? { relayId: peer.relayId } : {},
        ...suppressOutboundRelayUdp ? { relayUdpSend: false } : {}
      };
    }).sort((a2, b) => a2.link - b.link);
    const serialized = JSON.stringify(entries);
    if (serialized !== this.lastAdmission) {
      await this.call({ op: "admit", peers: entries });
      this.lastAdmission = serialized;
    }
    this.admissionAt = now();
    this.mirroredVersion = version;
    this.mirroredWebRtcRevision = rtcRev;
  }
  async connect(entry) {
    if (!this.options.admit(entry.id)) throw new Error("UNAUTHORIZED_PEER");
    await this.synchronizeAdmission();
    const dial = entry.dial;
    const expected = this.options.relayIdOf?.(entry.id);
    if (!expected || dial.relayId !== expected) throw new Error("PEER_ADDRESS_MISMATCH");
    const address = dial.preferUdp && dial.udp ? dial.udp : { link: this.linkFor(expected) };
    if ("link" in address) await this.relayUdpSettled();
    const key2 = toBase64Url(Uint8Array.from(entry.id.match(/../g), (part) => parseInt(part, 16)));
    const id = await this.call({ op: "connect", key: key2, address });
    const budgetMs = dialTimeoutMs(dial.timeoutMs);
    return new Promise((resolve, reject) => {
      if (this.closed) {
        reject(new Error("NATIVE_TRANSPORT_CLOSED"));
        return;
      }
      this.waiting.set(id, { resolve, reject, deadline: now() + budgetMs });
      this.wake();
    });
  }
  relayRoute() {
    if (!this.options.relay || this.closed) return null;
    if (this.relayUdpUp) return { via: "udp", rttMs: this.route?.via === "udp" ? this.route.rttMs : null };
    const suspension = this.route?.udpSuspension;
    return suspension ? { via: "websocket", rttMs: null, udpSuspension: suspension } : { via: "websocket", rttMs: null };
  }
  relayStalled(peerId) {
    if (this.closed || !this.supports("relay-udp-health")) return;
    void this.call({ op: "relayStalled", ...peerId ? { peer: peerId } : {} }).catch(() => void 0);
    this.wake();
  }
  notifyWebRtcNetworkChange(resetBackoff) {
    if (resetBackoff) {
      this.pathGeneration++;
      for (const channel of this.channels.values()) channel.markNetworkReset();
    }
    this.webrtcOverlay?.networkChanged({ resetBackoff });
    if (resetBackoff && !this.nativeMigration) this.drive(true);
  }
  networkChanged(options) {
    if (this.closed || !this.enhanced) return;
    const genBeforeMigrate = this.lastRebindGen;
    const migrate = this.call({ op: "migrate" });
    this.nativeMigration = migrate;
    this.notifyWebRtcNetworkChange(options?.resetWebRtcBackoff !== false);
    const finishMigration = () => {
      if (this.nativeMigration !== migrate) return;
      this.nativeMigration = null;
      this.pathGeneration++;
      this.drive(true);
    };
    void migrate.then(finishMigration, finishMigration);
    if (this.supports("udp-rebind")) {
      void migrate.then((res) => {
        if (this.closed) return;
        const nextPort = typeof res?.udpPort === "number" && Number.isInteger(res.udpPort) && res.udpPort > 0 && res.udpPort <= 65535 ? res.udpPort : this.identity.udpPort;
        if (res?.rebound === true && nextPort) {
          const forceSamePort = nextPort === this.portMapPort && this.lastRebindGen === genBeforeMigrate;
          if (this.refreshPortMap(nextPort, forceSamePort)) this.updateCandidates();
        } else if (nextPort) {
          this.refreshPortMap(nextPort, true);
        }
      }).catch(() => {
        if (!this.closed && this.identity.udpPort) this.refreshPortMap(this.identity.udpPort, true);
      });
    } else {
      void migrate.catch(() => void 0);
      if (this.identity.udpPort) this.refreshPortMap(this.identity.udpPort, true);
    }
    if (!this.readAddresses) {
      for (const channel of this.channels.values()) channel.onLocalNetworkChanged();
      this.wake();
      void this.refreshUdpServer(true);
      return;
    }
    this.pendingNetworkChangeNotify = true;
    this.wake();
    void this.refreshUdpServer(true);
    this.refreshLocalCandidates();
  }
  refreshLocalCandidates() {
    if (this.closed || !this.readAddresses) return;
    const generation = ++this.addressRefreshGeneration;
    const flushPendingNetworkChange = () => {
      if (!this.pendingNetworkChangeNotify) return;
      this.pendingNetworkChangeNotify = false;
      for (const channel of this.channels.values()) channel.onLocalNetworkChanged();
    };
    void this.readAddresses().then((addresses) => {
      if (this.closed || generation !== this.addressRefreshGeneration) return;
      if (addresses.length > 0) {
        const previous = this.lastNonemptyLocalAddresses;
        const unique = [...new Set(addresses.map(interfaceAddressKey))];
        this.lastNonemptyLocalAddresses = unique;
        if (previous.length > 0 && (unique.length !== previous.length || unique.some((address) => !previous.includes(address)))) {
          this.notifyWebRtcNetworkChange(true);
        }
      }
      const changed = !sameLocalAddresses(this.localAddresses, addresses);
      this.localAddresses = addresses;
      this.updateCandidates();
      if (this.pendingNetworkChangeNotify) {
        flushPendingNetworkChange();
      } else if (changed) {
        for (const channel of this.channels.values()) channel.rerankCandidates();
      }
    }).catch(() => {
      if (!this.closed && generation === this.addressRefreshGeneration) {
        flushPendingNetworkChange();
      }
    });
  }
  reserve(bytes) {
    if (this.pendingBytes + bytes > MAX_PENDING) throw new Error("NATIVE_TRANSPORT_BACKPRESSURE");
    this.pendingBytes += bytes;
  }
  reserveUnchecked(bytes) {
    this.pendingBytes += bytes;
  }
  release(bytes) {
    this.pendingBytes = Math.max(0, this.pendingBytes - bytes);
  }
  schedule(delay = now() < this.activeUntil ? FAST_POLL_MS : IDLE_POLL_MS) {
    if (this.closed || this.timer || this.polling) return;
    this.timerDelay = delay;
    this.timer = setTimeout(() => {
      this.timer = null;
      this.drive();
    }, delay);
  }
  wake() {
    this.activeUntil = now() + ACTIVE_WINDOW_MS;
    if (this.closed) return;
    if (!this.waits && !this.polling && now() - this.wokeAt < FAST_POLL_MS) {
      if (this.timer && this.timerDelay > FAST_POLL_MS) {
        clearTimeout(this.timer);
        this.timer = null;
      }
      this.schedule(FAST_POLL_MS);
      return;
    }
    this.wokeAt = now();
    this.drive();
  }
  isRelayAvailable(peerDeviceId) {
    return this.options.relay?.isAvailable?.(peerDeviceId) !== false;
  }
  admissionChanged() {
    this.wake();
  }
  drive(read = false) {
    if (read) this.mustRead = true;
    if (this.closed) return;
    if (this.polling) {
      this.again = true;
      return;
    }
    if (this.timer) {
      clearTimeout(this.timer);
      this.timer = null;
    }
    this.polling = true;
    void (async () => {
      try {
        if (this.binary) {
          await this.exchange();
          if (this.again && !this.closed) {
            this.again = false;
            await this.exchange();
          }
        } else {
          await this.writeFirst();
          await this.poll();
          if (this.again && !this.closed) {
            this.again = false;
            await this.writeFirst();
            await this.poll();
          }
        }
      } catch {
        this.polling = false;
        this.fail("poll");
        return;
      }
      this.polling = false;
      this.again = false;
      if (this.closed) return;
      if (this.parked.length) {
        this.drive();
        return;
      }
      if (!this.waits) this.schedule();
      else if (!this.binary) this.rest();
      else if (!this.resting) this.restBinary();
      else if (this.mustRead || this.busy()) this.kickRest();
    })();
  }
  busy() {
    return this.waiting.size > 0 || [...this.channels.values()].some((channel) => channel.moving);
  }
  hasQueuedWrites() {
    if (this.relayed.length > 0) return true;
    for (const channel of this.channels.values()) {
      if (channel.hasQueuedWrites) return true;
    }
    return false;
  }
  earliestDeadline() {
    let earliest = null;
    for (const waiting of this.waiting.values()) {
      if (earliest === null || waiting.deadline < earliest) earliest = waiting.deadline;
    }
    for (const channel of this.channels.values()) {
      const deadline = channel.earliestDeadline;
      if (deadline > 0 && (earliest === null || deadline < earliest)) earliest = deadline;
    }
    return earliest;
  }
  restWaitMs() {
    if (this.hasQueuedWrites()) return FAST_POLL_MS;
    const idleWaitMs = this.quiet() ? QUIET_WAIT_MS : IDLE_WAIT_MS;
    const earliest = this.earliestDeadline();
    if (earliest === null) return idleWaitMs;
    return Math.min(idleWaitMs, Math.max(FAST_POLL_MS, Math.ceil(earliest - now())));
  }
  quiet() {
    return this.binary && now() >= this.activeUntil;
  }
  async io(input, waitMs, kick) {
    if (this.closed) throw new Error("NATIVE_TRANSPORT_CLOSED");
    this.engine.assertCurrent?.();
    const output = await this.engine.io(input, waitMs, kick);
    this.engine.assertCurrent?.();
    if (this.closed) throw new Error("NATIVE_TRANSPORT_CLOSED");
    return output instanceof Uint8Array ? output : new Uint8Array(output);
  }
  async exchange() {
    await this.applyParked();
    if (this.closed) return;
    const version = this.options.admissionVersion?.();
    const changed = version === void 0 || version !== this.mirroredVersion || this.webrtcRevision !== this.mirroredWebRtcRevision;
    if (changed) await this.synchronizeAdmission();
    await this.synchronizeRelayUdp();
    const datagrams = [], parts = [];
    for (let bytes = 0; this.relayed.length && bytes + this.relayed[0].bytes.length <= MAX_IO_BYTES; ) {
      const { link, bytes: data } = this.relayed.shift();
      datagrams.push([link, data.length]);
      parts.push(data);
      bytes += data.length;
    }
    const writes = [], planned = [], budget = { bytes: MAX_IO_BYTES, writes: MAX_IO_WRITES };
    for (const channel of [...this.channels.values()]) {
      if (!channel.moving || !this.options.admit(channel.remoteId)) continue;
      planned.push(channel);
      try {
        await channel.prepareStreams();
      } catch (error) {
        this.closeChannelOnError(channel, error);
        this.engine.assertCurrent?.();
      }
    }
    if (this.closed) return;
    for (const channel of planned) {
      if (!channel.moving || !this.options.admit(channel.remoteId)) continue;
      try {
        writes.push(...channel.plan(budget));
      } catch (error) {
        this.closeChannelOnError(channel, error);
        this.engine.assertCurrent?.();
      }
    }
    for (const write of writes) parts.push(write.bytes);
    const read = !this.resting && (!this.waits || this.mustRead || parts.length > 0 || this.waiting.size > 0);
    if (read || parts.length) {
      if (read) {
        this.mustRead = false;
        this.polledAt = now();
      }
      const waitingAtPoll = new Map(this.waiting);
      const pathGeneration = this.pathGeneration;
      const header = { datagrams, writes: writes.map((write) => [write.channel.connectionId, write.outgoing.stream, write.bytes.length]), poll: read };
      const { value, payload } = decodeNativeIo(await this.io(encodeNativeIo(header, parts), 0, this.resting));
      if (!Array.isArray(value.written) || value.written.length !== writes.length) throw new Error("INVALID_NATIVE_IO");
      writes.forEach((write, index) => write.channel.consume(write.outgoing, value.written[index], write.bytes.length));
      await this.applyParked();
      if (value.poll) await this.applyPoll(readPoll(value.poll, payload), waitingAtPoll, pathGeneration, false);
    }
    for (const channel of planned) {
      if (this.closed) return;
      try {
        await channel.afterWrites();
      } catch (error) {
        this.closeChannelOnError(channel, error);
        this.engine.assertCurrent?.();
      }
    }
    if (!changed && now() - this.admissionAt >= ADMISSION_RECHECK_MS) await this.synchronizeAdmission();
  }
  async applyParked() {
    while (this.parked.length && !this.closed) {
      const { poll, waitingAtPoll, pathGeneration } = this.parked.shift();
      await this.applyPoll(poll, waitingAtPoll, pathGeneration, false);
    }
  }
  restBinary() {
    if (this.closed || this.resting) return;
    this.resting = true;
    const waitingAtPoll = new Map(this.waiting);
    const pathGeneration = this.pathGeneration;
    void this.io(encodeNativeIo({ poll: true }), this.restWaitMs(), false).then((output) => {
      this.resting = false;
      if (this.closed) return;
      if (output.length) {
        const { value, payload } = decodeNativeIo(output);
        if (value.poll) {
          this.polledAt = now();
          this.parked.push({ poll: readPoll(value.poll, payload), waitingAtPoll, pathGeneration });
        }
      }
      if (this.polling) {
        this.again = true;
        return;
      }
      if (this.parked.length) {
        this.drive();
        return;
      }
      const earliest = this.earliestDeadline();
      if (this.mustRead || this.hasQueuedWrites() || earliest !== null && now() >= earliest || this.mirrorChanged() || now() - this.polledAt >= (this.quiet() ? QUIET_FULL_POLL_MS : IDLE_FULL_POLL_MS)) {
        this.drive(true);
      } else {
        this.restBinary();
      }
    }).catch(() => {
      this.resting = false;
      this.fail("idle read");
    });
  }
  fail(stage) {
    if (this.closed) return;
    try {
      this.options.onLog?.("warn", `agent-net native transport failed during ${stage}; closing transport`);
    } catch {
    }
    try {
      this.options.onFatal?.();
    } catch {
    }
    void this.close().catch(() => void 0);
  }
  kickRest() {
    if (this.engine.kick) {
      try {
        this.engine.kick();
        return;
      } catch {
      }
    }
    if (!this.timer) this.timer = setTimeout(() => {
      this.timer = null;
      this.drive(true);
    }, FAST_POLL_MS);
  }
  async writeFirst() {
    if (this.options.admissionVersion?.() === void 0 || this.mirrorChanged()) return;
    for (const channel of [...this.channels.values()]) {
      if (!channel.moving || !this.options.admit(channel.remoteId)) continue;
      try {
        await channel.flush();
      } catch (error) {
        this.closeChannelOnError(channel, error);
        this.engine.assertCurrent?.();
      }
    }
  }
  rest() {
    if (this.closed) return;
    const round = ++this.waitRound;
    void this.engine.wait(this.restWaitMs()).then((work) => {
      if (this.closed) return;
      if (work) {
        this.drive();
        return;
      }
      if (round !== this.waitRound) return;
      const earliest = this.earliestDeadline();
      if (this.hasQueuedWrites() || earliest !== null && now() >= earliest || this.mirrorChanged() || now() - this.polledAt >= IDLE_FULL_POLL_MS) {
        this.drive();
      } else {
        this.rest();
      }
    }, () => {
      if (this.closed || !this.waits) return;
      this.waits = false;
      this.schedule(0);
    });
  }
  remoteKey(state) {
    const known = this.remoteKeys.get(state.id);
    if (known?.raw === state.remoteKey) return known.hex;
    const hex = keyHex(state.remoteKey);
    this.remoteKeys.set(state.id, { raw: state.remoteKey, hex });
    return hex;
  }
  mirrorChanged() {
    const relayUdpPending = this.canSyncRelayUdp() && ((this.options.relay.udpCredentials() ?? null) !== (this.relayCredentials ?? null) || this.relayUdpServer !== this.relaySyncedServer);
    return this.options.admissionVersion?.() !== this.mirroredVersion || this.webrtcRevision !== this.mirroredWebRtcRevision || relayUdpPending;
  }
  async poll() {
    this.polledAt = now();
    const version = this.options.admissionVersion?.();
    if (version === void 0 || version !== this.mirroredVersion || this.webrtcRevision !== this.mirroredWebRtcRevision || this.polledAt - this.admissionAt >= ADMISSION_RECHECK_MS) {
      await this.synchronizeAdmission();
    }
    await this.synchronizeRelayUdp();
    const waitingAtPoll = new Map(this.waiting);
    const pathGeneration = this.pathGeneration;
    await this.applyPoll(readPoll(await this.call({ op: "poll" }), null), waitingAtPoll, pathGeneration, true);
  }
  async applyPoll(result, waitingAtPoll, pathGeneration, flush) {
    for (const packet of result.packets) {
      const deviceId = this.deviceForLink.get(packet.link);
      if (deviceId) this.sendLinkPacket(deviceId, packet.data);
    }
    const nextRelayUdpUp = result.relayUdp === true && this.relayUdpFor === this.relayCredentials;
    if (this.relayUdpUp && !nextRelayUdpUp && this.relayUdpFor === this.relayCredentials) {
      this.relayUdpPreferAlternate = true;
    } else if (nextRelayUdpUp) {
      this.relayUdpPreferAlternate = false;
    }
    this.relayUdpUp = nextRelayUdpUp;
    if (this.relayUdpUp) for (const done of [...this.relayUdpWaiters]) done();
    if (result.relayRoute !== void 0) {
      this.route = readRoute(result.relayRoute);
      if (this.route?.udpSuspension) this.relayUdpPreferAlternate = true;
    }
    const traffic = this.options.udpTraffic;
    if (traffic && Array.isArray(result.udpTraffic) && result.udpTraffic.every((value) => Number.isSafeInteger(value) && value >= 0)) {
      Atomics.store(traffic, 0, BigInt(result.udpTraffic[0]));
      Atomics.store(traffic, 1, BigInt(result.udpTraffic[1]));
    }
    const rebind = result.udpRebind;
    const validPort = (value) => typeof value === "number" && Number.isInteger(value) && value > 0 && value <= 65535 ? value : null;
    const nextPortV6 = validPort(rebind?.portV6) ?? validPort(result.udpPortV6);
    if (rebind && Number.isInteger(rebind.gen) && rebind.gen > this.lastRebindGen && Number.isInteger(rebind.port) && rebind.port > 0 && rebind.port <= 65535) {
      const reason = readRebindReason(rebind.reason);
      if (reason) {
        this.lastRebindGen = rebind.gen;
        this.identity.udpPort = rebind.port;
        if (nextPortV6 !== null || result.udpPortV6 === null) this.identity.udpPortV6 = nextPortV6;
        this.dial.udp = { address: "0.0.0.0", port: rebind.port };
        this.mapped = [];
        this.stunObservations = [];
        this.lastLoggedDiagnostics = "";
        this.refreshPortMap(rebind.port, false);
        this.updateCandidates();
        for (const channel of this.channels.values()) channel.onLocalNetworkChanged();
        this.options.onLocalPortChanged?.(rebind.port, reason);
      }
    } else {
      const nextPort = validPort(result.udpPort);
      const portChanged = nextPort !== null && nextPort !== this.identity.udpPort;
      const portV6Changed = result.udpPortV6 !== void 0 && nextPortV6 !== (this.identity.udpPortV6 ?? null);
      if (portChanged || portV6Changed) {
        if (portChanged && nextPort !== null) {
          this.identity.udpPort = nextPort;
          this.dial.udp = { address: "0.0.0.0", port: nextPort };
          this.mapped = [];
          this.stunObservations = [];
          this.lastLoggedDiagnostics = "";
          this.refreshPortMap(nextPort, false);
        }
        if (portV6Changed) this.identity.udpPortV6 = nextPortV6;
        this.updateCandidates();
      }
    }
    const addressesEqual = (a2, b) => {
      if (a2 === b) return true;
      if (!a2 || !b || a2.length !== b.length) return false;
      for (let i = 0; i < a2.length; i++) {
        if (a2[i].address !== b[i].address || a2[i].port !== b[i].port) return false;
      }
      return true;
    };
    const readAddresses = (raw) => raw.filter((value) => value && typeof value.address === "string" && value.address.length <= 128 && Number.isInteger(value.port) && value.port > 0 && value.port <= 65535).slice(0, MAX_STUN_SERVERS);
    let diagnosticsChanged = false;
    if (Array.isArray(result.stunObservations)) {
      const observations = readAddresses(result.stunObservations);
      if (!addressesEqual(observations, this.stunObservations)) {
        this.stunObservations = observations;
        diagnosticsChanged = true;
      }
    }
    if (Array.isArray(result.mapped)) {
      const mapped = readAddresses(result.mapped);
      if (!addressesEqual(mapped, this.mapped)) {
        this.mapped = mapped;
        this.updateCandidates();
        diagnosticsChanged = false;
      }
    }
    if (diagnosticsChanged) this.maybeLogDiagnostics();
    const alive = new Set(result.connections.map((connection) => connection.id));
    for (const id of this.remoteKeys.keys()) if (!alive.has(id)) this.remoteKeys.delete(id);
    for (const state of result.connections) {
      let channel = this.channels.get(state.id);
      const key2 = this.remoteKey(state);
      if (!this.options.admit(key2)) {
        channel?.close({ drain: false });
        this.waiting.get(state.id)?.reject(new Error("NATIVE_CONNECTION_CLOSED"));
        this.waiting.delete(state.id);
        if (!channel) void this.call({ op: "close", id: state.id }).catch(() => void 0);
        continue;
      }
      if (state.dead || state.closedByPeer) {
        channel?.closeFromUnderlying();
        this.waiting.get(state.id)?.reject(new Error("NATIVE_CONNECTION_CLOSED"));
        this.waiting.delete(state.id);
        if (!channel) void this.call({ op: "close", id: state.id }).catch(() => void 0);
        continue;
      }
      try {
        if (!channel && state.established) {
          channel = new NativeChannel(this, state.id, key2);
          this.channels.set(state.id, channel);
          await channel.initialize();
          const waiting = this.waiting.get(state.id);
          if (waiting) {
            if (now() >= waiting.deadline) throw new Error("NATIVE_CONNECT_TIMEOUT");
            this.waiting.delete(state.id);
            waiting.resolve(channel);
          } else this.options.onIncoming(channel);
        }
        if (channel) {
          channel.receive(state, !this.nativeMigration && pathGeneration === this.pathGeneration);
          if (flush && channel.moving) await channel.flush();
        }
      } catch (error) {
        if (channel) this.closeChannelOnError(channel, error);
        this.waiting.get(state.id)?.reject(error instanceof Error ? error : new Error("NATIVE_CONNECTION_CLOSED"));
        this.waiting.delete(state.id);
        this.engine.assertCurrent?.();
      }
    }
    for (const [id, channel] of this.channels) {
      if (!alive.has(id)) {
        if (this.options.admit(channel.remoteId)) channel.closeFromUnderlying();
        else channel.close({ drain: false });
      }
    }
    for (const [id, waiting] of this.waiting) if (now() >= waiting.deadline || waitingAtPoll.get(id) === waiting && !alive.has(id)) {
      this.waiting.delete(id);
      waiting.reject(new Error("NATIVE_CONNECT_TIMEOUT"));
      void this.call({ op: "close", id }).catch(() => void 0);
    }
    if (this.waiting.size > 0 || [...this.channels.values()].some((channel) => channel.moving) || result.connections.some((state) => !state.established || state.unacked || state.data.length > 0 || state.events.length > 0 || state.buffered?.some(([, bytes]) => bytes > 0))) this.activeUntil = now() + ACTIVE_WINDOW_MS;
  }
  sendLinkPacket(deviceId, data) {
    if (this.options.relay?.guest?.canSend(deviceId) === false) return;
    if (data.byteLength <= WEBRTC_SEND_PACKET_SIZE && this.webrtcOverlay?.send(deviceId, data)) return;
    this.options.relay?.uplink.send(deviceId, data);
  }
  admits(remoteId) {
    return this.options.admit(remoteId);
  }
  closeChannelOnError(channel, error) {
    const message = error instanceof Error ? error.message : String(error ?? "");
    if (message === "CONNECTION_CLOSED" && this.options.admit(channel.remoteId)) {
      channel.closeFromUnderlying();
      return;
    }
    channel.close({ drain: false });
  }
  detach(id) {
    this.channels.delete(id);
    if (!this.closed) void this.call({ op: "close", id }).catch(() => void 0);
  }
  async close() {
    if (this.closed) return;
    this.closed = true;
    if (this.timer) clearTimeout(this.timer);
    this.timer = null;
    if (this.udpRefresh) clearInterval(this.udpRefresh);
    this.udpRefresh = null;
    await this.portMapper?.close().catch(() => void 0);
    const ids = [...this.channels.keys(), ...this.waiting.keys()];
    for (const pending of this.waiting.values()) pending.reject(new Error("NATIVE_TRANSPORT_CLOSED"));
    this.waiting.clear();
    this.parked = [];
    this.relayed = [];
    for (const done of [...this.relayUdpWaiters]) done();
    if (this.enhanced && ids.length) {
      try {
        this.engine.assertCurrent?.();
        for (const id of ids) await this.engine.command({ op: "close", id });
        const polled = readPoll(await this.engine.command({ op: "poll" }), null);
        for (const packet of polled.packets) {
          const deviceId = this.deviceForLink.get(packet.link);
          if (deviceId) this.sendLinkPacket(deviceId, packet.data);
        }
      } catch {
      }
    }
    for (const channel of [...this.channels.values()]) channel.close({ drain: false });
    this.channels.clear();
    this.webrtcOverlay?.close();
    await this.engine.destroy();
  }
};
var Outgoing = class {
  constructor(priority, reserved) {
    __publicField(this, "priority", priority);
    __publicField(this, "reserved", reserved);
    __publicField(this, "stream", null);
    __publicField(this, "items", []);
    __publicField(this, "queued", 0);
    __publicField(this, "core", 0);
    __publicField(this, "short", false);
  }
  push(bytes, guard, resend, handoffOnDispose) {
    this.items.push({
      bytes,
      offset: 0,
      ...guard ? { guard } : {},
      ...resend ? { resend: true } : {},
      ...handoffOnDispose ? { handoffOnDispose: true } : {}
    });
    this.queued += bytes.length;
  }
};
var Body = class extends Outgoing {
  constructor() {
    super(...arguments);
    __publicField(this, "closing", false);
    __publicField(this, "ended", false);
    __publicField(this, "abandoned", false);
  }
};
var NativeChannel = class {
  constructor(owner, id, remoteId) {
    __publicField(this, "owner", owner);
    __publicField(this, "id", id);
    __publicField(this, "remoteId", remoteId);
    __publicField(this, "events", new ChannelEvents());
    __publicField(this, "data", new Outgoing("normal", true));
    __publicField(this, "guardedData", new Outgoing("normal", true));
    __publicField(this, "control", new Outgoing("interactive", false));
    __publicField(this, "lanes", null);
    __publicField(this, "bodies", []);
    __publicField(this, "streams", /* @__PURE__ */ new Map());
    __publicField(this, "state", null);
    __publicField(this, "exchange", new CandidateExchange());
    __publicField(this, "candidates", []);
    __publicField(this, "probedCandidates", /* @__PURE__ */ new Set());
    __publicField(this, "nextProbe", 0);
    __publicField(this, "disposed", false);
    __publicField(this, "closeDeadline", 0);
    __publicField(this, "finished", false);
    __publicField(this, "sessionCapable", false);
    __publicField(this, "sessionsDeclared", false);
    __publicField(this, "peerSessionFeatures", []);
    __publicField(this, "sessionCapableHandlers", []);
    __publicField(this, "sessionHandler", null);
    __publicField(this, "earlySession", []);
    __publicField(this, "earlySessionBytes", 0);
    __publicField(this, "bodyHandler", null);
    __publicField(this, "earlyBodies", []);
    __publicField(this, "bodiesDeclared", false);
    __publicField(this, "drainHandlers", []);
    __publicField(this, "sessionDrainHandlers", []);
    __publicField(this, "pathHandlers", []);
    __publicField(this, "streamResetHandlers", []);
    __publicField(this, "peerDataResetState", "unknown");
    __publicField(this, "pendingGuarded", []);
    __publicField(this, "pendingGuardedBytes", 0);
    __publicField(this, "peerControlEnded", false);
    __publicField(this, "peerDrainDeadline", 0);
    __publicField(this, "endedInboundData", /* @__PURE__ */ new Set());
    __publicField(this, "expectedCloseDataStreams", null);
    __publicField(this, "closeBoundarySent", false);
    __publicField(this, "dataNeedsPrefix", false);
    __publicField(this, "guardedDataNeedsPrefix", true);
    __publicField(this, "reportedPath", "");
    __publicField(this, "directRouteStartedAt", null);
    __publicField(this, "directRouteGeneration", null);
    __publicField(this, "webrtcDeviceId", null);
    __publicField(this, "webrtcPort", null);
    __publicField(this, "lastUnderlyingDirectUdp", false);
    __publicField(this, "networkResetPending", false);
    __publicField(this, "controlReady", false);
    __publicField(this, "adopted", false);
    __publicField(this, "earlyRtcControls", []);
    __publicField(this, "router");
    __publicField(this, "plannedFrom", 0);
    __publicField(this, "plannedSessionFrom", 0);
    const fire = (command) => {
      void owner.call({ ...command, id }).catch(() => void 0);
    };
    this.router = owner.enhanced && owner.supports("path-routing") ? new PathRouter({
      closed: () => this.events.closed || this.disposed,
      path: () => this.events.closed || !this.state?.path ? null : "link" in this.state.path ? "relay" : "direct",
      directAddress: () => this.directAddress(),
      activeRttMs: () => this.state?.path && "link" in this.state.path && this.webrtcDeviceId && this.owner.webrtcOverlay?.isActive(this.webrtcDeviceId) ? null : (this.state?.rttUs ?? 0) > 0 ? this.state.rttUs / 1e3 : null,
      relayAddress: () => {
        const link = owner.linkOf(remoteId);
        return link ? { link } : null;
      },
      probe: (address) => fire({ op: "probe", address }),
      measure: (address) => fire({ op: "measure", address }),
      setPreferRelay: (prefer) => fire({ op: "preferRelay", prefer }),
      writeControl: (line) => {
        this.control.push(utf8(line));
        owner.wake();
      },
      onRelayReprobe: () => this.sendSupplement(),
      localRelayVia: () => owner.relayRoute()?.via ?? null,
      onRelayDiagnostics: (info) => owner.logPeerRelayDiagnostics(remoteId, info),
      wireBytes: () => this.state ? this.state.sent + this.state.received : null,
      onRouteEvent: (event) => owner.logPeerRouteEvent(remoteId, event)
    }, NATIVE_REPROBE_MS, void 0, void 0, () => owner.localNetworkInfo()) : null;
    this.router?.start();
  }
  get peerDataReset() {
    return this.peerDataResetState === "supported";
  }
  async initialize() {
    this.data.stream = await this.owner.call({ op: "openStream", id: this.id });
    await this.owner.call({ op: "write", id: this.id, stream: this.data.stream, data: toBase64Url(Uint8Array.of(DATA)) });
    this.control.stream = await this.owner.call({ op: "openStream", id: this.id, priority: "interactive" });
    const bytes = concatBytes([Uint8Array.of(CONTROL), utf8(JSON.stringify({ candidates: this.exchange.start(this.owner.candidates()), dataReset: true }) + "\n")]);
    await this.owner.call({ op: "write", id: this.id, stream: this.control.stream, data: toBase64Url(bytes) });
    this.controlReady = true;
    this.router?.announceRelayVia();
    if (this.adopted) this.attachWebRtc();
  }
  onAdopted() {
    this.adopted = true;
    if (this.controlReady) this.attachWebRtc();
  }
  attachWebRtc() {
    const overlay = this.owner.webrtcOverlay;
    if (!overlay || this.webrtcPort || this.events.closed || this.disposed) return;
    const deviceId = this.owner.relayIdFor(this.remoteId);
    if (!deviceId) return;
    this.webrtcDeviceId = deviceId;
    const port = {
      sendControl: (message) => {
        if (this.events.closed || this.disposed) return;
        this.control.push(utf8(`${JSON.stringify(message)}
`));
        this.owner.wake();
      },
      deliverDatagram: (datagram) => this.owner.deliverLinkDatagram(deviceId, datagram),
      relayRttMs: () => (this.state?.rttUs ?? 0) > 0 ? this.state.rttUs / 1e3 : null,
      isRelayAvailable: () => this.owner.isRelayAvailable(deviceId),
      isDirectUdp: () => Boolean(this.state?.path && !("link" in this.state.path)),
      isRelayPreferred: () => this.router?.effectivePreferRelay() === true,
      isDirectPreferred: () => this.router?.effectivePreferDirect() === true,
      onRouteChanged: (route, pairGeneration) => {
        this.observeDirectRoute(route, pairGeneration);
      },
      onActiveChanged: () => {
        this.owner.noteWebRtcStateChanged();
        if (!this.events.closed && !this.disposed) {
          const current = this.path();
          const rtcRoute = this.owner.webrtcOverlay?.webrtcRoute(deviceId) ?? null;
          this.observeDirectRoute(rtcRoute);
          const tag = rtcRoute ? `webrtc:${rtcRoute}` : this.state?.path ? "link" in this.state.path ? "relay" : `${this.state.path.address}:${this.state.path.port}` : "";
          if (tag !== this.reportedPath) {
            this.reportedPath = tag;
            for (const handler of this.pathHandlers) handler(current);
          }
        }
      }
    };
    this.webrtcPort = port;
    overlay.attachPeer(deviceId, port);
    for (const queued of this.earlyRtcControls.splice(0)) {
      overlay.onControl(deviceId, queued, port);
    }
  }
  sendSupplement() {
    this.exchange.supplement((line) => {
      this.control.push(utf8(line));
      this.owner.wake();
    });
  }
  observeDirectRoute(route, pairGeneration) {
    if (route === "direct") {
      if (this.directRouteStartedAt === null || pairGeneration !== void 0 && pairGeneration !== this.directRouteGeneration) {
        this.directRouteStartedAt = now();
      }
      if (pairGeneration !== void 0) this.directRouteGeneration = pairGeneration;
    } else {
      this.directRouteStartedAt = null;
      if (route === null) this.directRouteGeneration = null;
    }
  }
  announceCandidates() {
    if (this.events.closed) return;
    this.control.push(utf8(JSON.stringify({ candidates: this.exchange.start(this.owner.candidates()) }) + "\n"));
    this.owner.wake();
  }
  rerankCandidates() {
    if (this.router) {
      this.router.rerankCandidates();
      return;
    }
    if (this.candidates.length === 0) return;
    const reranked = prioritizeVpn(this.candidates, this.owner.localNetworkInfo());
    if (sameCandidateOrder(this.candidates, reranked)) return;
    this.candidates = reranked;
  }
  onLocalNetworkChanged() {
    if (this.router) {
      this.router.onLocalNetworkChanged();
      return;
    }
    if (this.candidates.length === 0) return;
    this.candidates = prioritizeVpn(this.candidates, this.owner.localNetworkInfo());
    this.probedCandidates.clear();
    this.nextProbe = 0;
    this.owner.wake();
  }
  directStalled() {
    if (this.events.closed || this.disposed) return;
    this.router?.onDirectStalled();
    if (this.webrtcDeviceId) this.owner.webrtcOverlay?.noteDirectStall(this.webrtcDeviceId);
  }
  scrubPendingGuarded() {
    if (this.disposed || this.pendingGuarded.length === 0) return;
    let moved = false;
    for (let i = 0; i < this.pendingGuarded.length; ) {
      const entry = this.pendingGuarded[i];
      if (!entry.guard.isAuthorized()) {
        this.pendingGuarded.splice(i, 1);
        this.pendingGuardedBytes -= entry.bytes.length;
        this.owner.release(entry.bytes.length);
        const replacement = entry.guard.replacement;
        if (replacement && replacement.length > 0) {
          this.owner.reserveUnchecked(replacement.length);
          this.enqueueData(replacement, void 0, entry.resend, true);
        }
        moved = true;
        continue;
      }
      i += 1;
    }
    if (moved) this.owner.wake();
  }
  handoffUnstartedPendingGuarded(handoffReplacements = false, extraHandoff = []) {
    const handoff = [...extraHandoff];
    const queued = this.pendingGuarded.splice(0);
    this.pendingGuardedBytes = 0;
    for (const entry of queued) {
      this.owner.release(entry.bytes.length);
      if (!entry.guard.isAuthorized()) {
        const replacement = entry.guard.replacement;
        if (replacement && replacement.length > 0) {
          if (!handoffReplacements && !this.disposed) {
            this.owner.reserveUnchecked(replacement.length);
            this.enqueueData(replacement, void 0, entry.resend, true);
          } else {
            handoff.push({ bytes: replacement, ...entry.resend ? { resend: true } : {}, handoffOnClose: true });
          }
        }
        continue;
      }
      handoff.push({ bytes: entry.bytes, guard: entry.guard, ...entry.resend ? { resend: true } : {} });
    }
    if (handoff.length > 0) {
      for (const handler of this.streamResetHandlers) handler(handoff);
    }
  }
  flushPendingGuarded(state) {
    if (this.peerDataResetState === "unknown") this.peerDataResetState = state;
    if (this.disposed || this.pendingGuarded.length === 0) return;
    if (this.closeDeadline > 0 && !this.peerDataReset) {
      this.handoffUnstartedPendingGuarded();
      this.owner.wake();
      return;
    }
    const queued = this.pendingGuarded.splice(0);
    this.pendingGuardedBytes = 0;
    for (const entry of queued) {
      if (!entry.guard.isAuthorized()) {
        this.owner.release(entry.bytes.length);
        const replacement = entry.guard.replacement;
        if (replacement && replacement.length > 0) {
          this.owner.reserveUnchecked(replacement.length);
          this.enqueueData(replacement, void 0, entry.resend, true);
        }
        continue;
      }
      if (this.peerDataReset) {
        this.enqueueGuardedData(entry.bytes, entry.guard, entry.resend);
      } else {
        this.enqueueData(entry.bytes, entry.guard, entry.resend);
      }
    }
    this.owner.wake();
  }
  enqueueData(bytes, guard, resend, handoffOnDispose) {
    if (this.dataNeedsPrefix) {
      this.dataNeedsPrefix = false;
      this.owner.reserveUnchecked(1);
      this.data.push(Uint8Array.of(DATA));
    }
    this.data.push(bytes, guard, resend, handoffOnDispose);
  }
  enqueueGuardedData(bytes, guard, resend) {
    if (this.guardedDataNeedsPrefix) {
      this.guardedDataNeedsPrefix = false;
      this.owner.reserveUnchecked(1);
      this.guardedData.push(Uint8Array.of(DATA));
    }
    this.guardedData.push(bytes, guard, resend);
  }
  send(bytes, guard, resend, handoffOnDispose = false) {
    if (this.events.closed) throw new Error("NATIVE_CONNECTION_CLOSED");
    if (guard && !guard.isAuthorized()) {
      if (!guard.replacement || guard.replacement.length === 0) return;
      bytes = guard.replacement;
      guard = void 0;
      handoffOnDispose = true;
    }
    this.owner.reserve(bytes.length);
    if (guard) {
      if (this.peerDataResetState === "supported") {
        this.enqueueGuardedData(bytes.slice(), guard, resend);
      } else if (this.peerDataResetState === "legacy") {
        this.enqueueData(bytes.slice(), guard, resend);
      } else {
        this.pendingGuarded.push({ bytes: bytes.slice(), guard, ...resend ? { resend: true } : {} });
        this.pendingGuardedBytes += bytes.length;
        return;
      }
    } else {
      this.enqueueData(bytes.slice(), void 0, resend, handoffOnDispose);
    }
    this.owner.wake();
  }
  get bufferedAmount() {
    return this.data.queued + this.guardedData.queued + this.pendingGuardedBytes + this.control.queued;
  }
  get hasQueuedWrites() {
    const revocablePendingGuarded = this.pendingGuardedBytes > 0 && this.pendingGuarded.some((entry) => !entry.guard.isAuthorized());
    return !this.disposed && (this.data.queued > 0 || this.guardedData.queued > 0 || revocablePendingGuarded || this.control.queued > 0 || this.lanes !== null && (this.lanes.control.queued > 0 || this.lanes.normal.queued > 0 || this.lanes.background.queued > 0) || this.bodies.some((body) => body.queued > 0 || body.closing && !body.ended));
  }
  get earliestDeadline() {
    if (this.disposed) return 0;
    if (this.closeDeadline > 0 && this.peerDrainDeadline > 0) return Math.min(this.closeDeadline, this.peerDrainDeadline);
    return this.closeDeadline || this.peerDrainDeadline;
  }
  get moving() {
    return !this.disposed && (this.closeDeadline > 0 || this.peerDrainDeadline > 0 || this.hasQueuedWrites);
  }
  get sessionBodies() {
    return this.owner.bodies;
  }
  onDrain(handler) {
    this.drainHandlers.push(handler);
  }
  onStreamReset(handler) {
    this.streamResetHandlers.push(handler);
  }
  declareSessions(features = []) {
    if (!this.owner.enhanced || this.sessionsDeclared || this.events.closed) return;
    this.sessionsDeclared = true;
    this.bodiesDeclared = features.includes(AGENT_NET_SESSION_V2);
    this.control.push(utf8(`${JSON.stringify({ session: [AGENT_NET_SESSION_V1, ...features] })}
`));
    this.owner.wake();
  }
  sessionFeatures() {
    return this.peerSessionFeatures;
  }
  onSessionCapable(handler) {
    if (this.sessionCapable) handler();
    else this.sessionCapableHandlers.push(handler);
  }
  sessionWire() {
    if (!this.sessionCapable || this.events.closed) return null;
    if (!this.lanes) {
      const open = (lane) => {
        const outgoing = new Outgoing(SESSION_LANE_PRIORITY[lane], false);
        outgoing.push(Uint8Array.of(SESSION_LANE_KINDS[lane]));
        return outgoing;
      };
      this.lanes = { control: open("control"), normal: open("normal"), background: open("background") };
    }
    const lanes = this.lanes, channel = this;
    return {
      write: (lane, bytes) => {
        if (!this.events.closed) {
          lanes[lane].push(bytes);
          this.owner.wake();
        }
      },
      get bufferedAmount() {
        return channel.sessionBufferedAmount();
      },
      onData: (handler) => {
        this.sessionHandler = handler;
        for (const [lane, bytes] of this.earlySession.splice(0)) handler(lane, bytes);
        this.earlySessionBytes = 0;
      },
      openBody: (lane, key2) => this.openBody(lane, key2),
      onBody: (handler) => {
        this.bodyHandler = handler;
        for (const [key2, bytes] of this.earlyBodies.splice(0)) handler(key2, bytes);
      },
      onDrain: (handler) => {
        this.sessionDrainHandlers.push(handler);
      }
    };
  }
  sessionBufferedAmount() {
    if (!this.lanes) return this.bodiesBuffered();
    return this.lanes.control.queued + this.lanes.control.core + this.lanes.normal.queued + this.lanes.normal.core + this.lanes.background.queued + this.bodiesBuffered();
  }
  notifySessionDrain(before) {
    if (this.disposed || !this.owner.enhanced || !this.sessionDrainHandlers.length) return;
    if (this.sessionBufferedAmount() < before) {
      for (const handler of this.sessionDrainHandlers) handler();
    }
  }
  bodiesBuffered() {
    let total = 0;
    for (const body of this.bodies) total += body.queued + (body.priority === "background" ? 0 : body.core);
    return total;
  }
  openBody(lane, key2) {
    if (!this.owner.bodies || this.events.closed || this.bodies.length >= MAX_NATIVE_BODIES) return null;
    const body = new Body(SESSION_LANE_PRIORITY[lane], false);
    const head = new Uint8Array(SESSION_BODY_HEADER_BYTES);
    head[0] = SESSION_BODY_KIND;
    new DataView(head.buffer).setUint32(1, key2, false);
    body.push(head);
    this.bodies.push(body);
    this.owner.wake();
    return {
      write: (bytes) => {
        if (!this.events.closed && !body.closing) {
          body.push(bytes);
          this.owner.wake();
        }
      },
      finish: () => {
        if (!body.closing) {
          body.closing = true;
          this.owner.wake();
        }
      },
      abandon: () => this.abandonBody(body)
    };
  }
  abandonBody(body) {
    if (body.abandoned || this.disposed) return;
    body.abandoned = true;
    body.closing = true;
    body.items = [];
    body.queued = 0;
    if (!body.ended) {
      this.owner.wake();
      return;
    }
    if (body.stream !== null) {
      void this.owner.call({ op: "abandon", id: this.id, stream: body.stream }).catch(() => void 0);
    }
  }
  sessionBody(key2, bytes) {
    if (this.bodyHandler) {
      this.bodyHandler(key2, bytes);
      return;
    }
    this.earlySessionBytes += (bytes?.length ?? 0) + EARLY_BODY_EVENT_BYTES;
    if (this.earlySessionBytes > MAX_EARLY_SESSION_BYTES) {
      this.close({ drain: false });
      return;
    }
    this.earlyBodies.push([key2, bytes && bytes.slice()]);
  }
  sessionData(lane, bytes) {
    if (this.sessionHandler) {
      this.sessionHandler(lane, bytes);
      return;
    }
    this.earlySessionBytes += bytes.length;
    if (this.earlySessionBytes > MAX_EARLY_SESSION_BYTES) {
      this.close({ drain: false });
      return;
    }
    this.earlySession.push([lane, bytes.slice()]);
  }
  order() {
    if (!this.owner.enhanced) return [this.data, this.guardedData];
    const bodies = (priority) => this.bodies.filter((body) => body.priority === priority && !body.ended);
    return [
      this.control,
      ...this.lanes ? [this.lanes.control] : [],
      ...bodies("interactive"),
      ...this.lanes ? [this.lanes.normal] : [],
      ...bodies("normal"),
      this.data,
      this.guardedData,
      ...this.lanes ? [this.lanes.background] : [],
      ...bodies("background")
    ];
  }
  get connectionId() {
    return this.id;
  }
  async flush() {
    if (this.disposed) return;
    if (this.closeDeadline && now() >= this.closeDeadline) {
      this.dispose(true);
      return;
    }
    this.scrubPendingGuarded();
    if (this.peerDrainDeadline && now() >= this.peerDrainDeadline) {
      this.peerDrainDeadline = 0;
      this.close();
    }
    const before = this.bufferedAmount;
    const beforeSession = this.sessionBufferedAmount();
    for (const outgoing of this.order()) {
      if (this.disposed) return;
      if (outgoing.items.length) await this.flushStream(outgoing);
    }
    await this.drained(before, beforeSession);
  }
  async drained(before, beforeSession) {
    if (this.disposed) return;
    if (this.owner.enhanced && this.bufferedAmount < before) for (const handler of this.drainHandlers) handler();
    this.notifySessionDrain(beforeSession);
    for (const body of [...this.bodies]) {
      if (!body.closing || body.ended || body.items.length || this.disposed) continue;
      body.ended = true;
      if (body.stream !== null) await this.owner.call({ op: body.abandoned ? "abandon" : "finish", id: this.id, stream: body.stream });
    }
    if (this.disposed) return;
    const order = this.order();
    if (this.closeDeadline && !this.finished && this.pendingGuarded.length === 0 && order.every((outgoing) => !outgoing.items.length)) {
      if (!this.closeBoundarySent && this.control.stream !== null) {
        this.closeBoundarySent = true;
        const closeDataStreams = [this.data.stream, this.guardedData.stream].filter((s) => s !== null);
        this.control.push(utf8(JSON.stringify({ closeDataStreams }) + "\n"));
        this.owner.wake();
        return;
      }
      this.finished = true;
      for (const outgoing of order) if (outgoing.stream !== null) await this.owner.call({ op: "finish", id: this.id, stream: outgoing.stream });
    }
  }
  resolveGuardedItems(outgoing) {
    if ((outgoing === this.data || outgoing === this.guardedData) && outgoing.items.length > 0 && outgoing.items[0].offset > 0 && outgoing.items[0].guard && !outgoing.items[0].guard.isAuthorized()) {
      const head = outgoing.items[0];
      const surviving = [];
      if (head.guard.replacement && head.guard.replacement.length > 0) {
        surviving.push({ bytes: head.guard.replacement, ...head.resend ? { resend: true } : {}, handoffOnClose: true });
      }
      for (let i = 1; i < outgoing.items.length; i++) {
        const item = outgoing.items[i];
        if (item.guard && !item.guard.isAuthorized()) {
          if (item.guard.replacement && item.guard.replacement.length > 0) {
            surviving.push({ bytes: item.guard.replacement, ...item.resend ? { resend: true } : {}, handoffOnClose: true });
          }
        } else {
          surviving.push({
            bytes: item.bytes,
            ...item.guard ? { guard: item.guard } : {},
            ...item.resend ? { resend: true } : {},
            ...item.handoffOnDispose ? { handoffOnClose: true } : {}
          });
        }
      }
      if (outgoing.reserved && outgoing.queued > 0) this.owner.release(outgoing.queued);
      outgoing.items.length = 0;
      outgoing.queued = 0;
      outgoing.short = false;
      const stream = outgoing.stream;
      outgoing.stream = null;
      if (stream !== null) {
        void this.owner.call({ op: "abandon", id: this.id, stream }).catch(() => void 0);
      }
      if (this.peerDataReset && outgoing === this.guardedData) {
        this.guardedDataNeedsPrefix = true;
        for (const entry of surviving) {
          if (!entry.guard) {
            if (this.dataNeedsPrefix) {
              this.dataNeedsPrefix = false;
              this.owner.reserveUnchecked(1);
              this.data.push(Uint8Array.of(DATA));
            }
            this.owner.reserveUnchecked(entry.bytes.length);
            this.data.push(entry.bytes, void 0, entry.resend, true);
          } else {
            if (this.guardedDataNeedsPrefix) {
              this.guardedDataNeedsPrefix = false;
              this.owner.reserveUnchecked(1);
              this.guardedData.push(Uint8Array.of(DATA));
            }
            this.owner.reserveUnchecked(entry.bytes.length);
            this.guardedData.push(entry.bytes, entry.guard, entry.resend);
          }
        }
        if (surviving.length > 0) this.owner.wake();
        return false;
      }
      for (const handler of this.streamResetHandlers) handler(surviving);
      this.close({ drain: false });
      return true;
    }
    for (let i = 0; i < outgoing.items.length; ) {
      const item = outgoing.items[i];
      if (item.offset === 0 && item.guard && !item.guard.isAuthorized()) {
        outgoing.queued -= item.bytes.length;
        if (outgoing.reserved) this.owner.release(item.bytes.length);
        const replacement = item.guard.replacement;
        if (replacement && replacement.length > 0) {
          item.bytes = replacement;
          item.guard = void 0;
          item.handoffOnDispose = true;
          outgoing.queued += replacement.length;
          if (outgoing.reserved) this.owner.reserveUnchecked(replacement.length);
          i += 1;
        } else {
          outgoing.items.splice(i, 1);
        }
        continue;
      }
      i += 1;
    }
    return false;
  }
  async prepareStreams() {
    if (this.disposed) return;
    if (this.closeDeadline && now() >= this.closeDeadline) {
      this.dispose(true);
      return;
    }
    this.scrubPendingGuarded();
    if (this.peerDrainDeadline && now() >= this.peerDrainDeadline) {
      this.peerDrainDeadline = 0;
      this.close();
    }
    for (const outgoing of this.order()) {
      while (outgoing.items.length && outgoing.items[0].offset >= outgoing.items[0].bytes.length) outgoing.items.shift();
      if (this.resolveGuardedItems(outgoing)) return;
      if (!outgoing.items.length || outgoing.stream !== null) continue;
      await this.open(outgoing);
      if (this.disposed) return;
    }
  }
  plan(budget) {
    if (this.disposed) return [];
    if (this.closeDeadline && now() >= this.closeDeadline) {
      this.dispose();
      return [];
    }
    this.plannedFrom = this.bufferedAmount;
    this.plannedSessionFrom = this.sessionBufferedAmount();
    const writes = [];
    for (const outgoing of this.order()) {
      while (outgoing.items.length && outgoing.items[0].offset >= outgoing.items[0].bytes.length) outgoing.items.shift();
      if (this.resolveGuardedItems(outgoing)) return [];
      if (!outgoing.items.length || outgoing.stream === null || budget.bytes <= 0 || budget.writes <= 0) continue;
      let index = 0, offset = outgoing.items[0].offset;
      for (let turn = 0; turn < (outgoing.short ? 1 : WRITES_PER_STREAM) && index < outgoing.items.length && budget.bytes > 0 && budget.writes > 0; turn++) {
        const item = outgoing.items[index];
        const bytes = item.bytes.subarray(offset, offset + Math.min(WRITE_CHUNK, budget.bytes));
        if (bytes.length) {
          writes.push({ channel: this, outgoing, bytes });
          budget.bytes -= bytes.length;
          budget.writes -= 1;
        }
        offset += bytes.length;
        if (offset >= item.bytes.length) {
          index++;
          offset = 0;
        }
      }
    }
    return writes;
  }
  consume(outgoing, written, planned) {
    if (this.disposed) return;
    if (written === -1 && this.owner.admits(this.remoteId)) {
      this.closeFromUnderlying();
      return;
    }
    if (!Number.isInteger(written) || written < 0 || written > planned) {
      this.close({ drain: false });
      return;
    }
    outgoing.short = written < planned;
    for (let left = written; outgoing.items.length; ) {
      const item = outgoing.items[0], taken = Math.min(left, item.bytes.length - item.offset);
      item.offset += taken;
      left -= taken;
      outgoing.queued -= taken;
      if (outgoing.reserved) this.owner.release(taken);
      if (item.offset < item.bytes.length) break;
      outgoing.items.shift();
    }
  }
  async afterWrites() {
    if (this.disposed) return;
    if (this.closeDeadline && now() >= this.closeDeadline) {
      this.dispose();
      return;
    }
    await this.drained(this.plannedFrom, this.plannedSessionFrom);
  }
  async open(outgoing) {
    if (!(outgoing instanceof Body)) {
      outgoing.stream = await this.owner.call({ op: "openStream", id: this.id, priority: outgoing.priority });
      return true;
    }
    try {
      outgoing.stream = await this.owner.call({ op: "openStream", id: this.id, priority: outgoing.priority });
    } catch (error) {
      if (error?.message === "STREAM_LIMIT") return false;
      throw error;
    }
    return true;
  }
  async flushStream(outgoing) {
    if (this.resolveGuardedItems(outgoing)) return;
    if (!outgoing.items.length) return;
    if (outgoing.stream === null && !await this.open(outgoing)) return;
    for (let turn = 0; turn < WRITES_PER_STREAM && outgoing.items.length && !this.disposed; turn++) {
      if (this.resolveGuardedItems(outgoing)) return;
      if (!outgoing.items.length) break;
      if (outgoing.stream === null) {
        if (!await this.open(outgoing)) return;
        if (this.disposed) return;
        if (this.resolveGuardedItems(outgoing)) return;
        if (!outgoing.items.length || outgoing.stream === null) break;
      }
      const item = outgoing.items[0], part = item.bytes.subarray(item.offset, item.offset + WRITE_CHUNK);
      const written = await this.owner.call({ op: "write", id: this.id, stream: outgoing.stream, data: toBase64Url(part) });
      if (!Number.isInteger(written) || written < 0 || written > part.length) throw new Error("INVALID_NATIVE_WRITE");
      if (!written) break;
      item.offset += written;
      outgoing.queued -= written;
      if (outgoing.reserved) this.owner.release(written);
      if (item.offset === item.bytes.length) outgoing.items.shift();
    }
  }
  receive(state, currentPathSnapshot) {
    this.state = {
      path: currentPathSnapshot ? state.path : this.state?.path,
      rttUs: state.rttUs,
      sent: state.sent,
      received: state.received,
      rotations: state.rotations
    };
    if (currentPathSnapshot && !this.events.closed && state.path) {
      const isLink = "link" in state.path;
      const isDirectUdp = !isLink;
      const networkResetPending = this.networkResetPending;
      this.networkResetPending = false;
      if (isDirectUdp !== this.lastUnderlyingDirectUdp) {
        this.lastUnderlyingDirectUdp = isDirectUdp;
        if (this.webrtcDeviceId && this.webrtcPort) {
          this.owner.webrtcOverlay?.setDirectUdp(this.webrtcDeviceId, isDirectUdp, this.webrtcPort, {
            bypassFallbackGrace: networkResetPending && !isDirectUdp
          });
        }
      }
      this.router?.observePath(isLink ? "relay" : "direct");
      const rtcRoute = isLink && this.webrtcDeviceId ? this.owner.webrtcOverlay?.webrtcRoute(this.webrtcDeviceId) ?? null : null;
      this.observeDirectRoute(rtcRoute);
      const tag = rtcRoute ? `webrtc:${rtcRoute}` : "link" in state.path ? "relay" : `${state.path.address}:${state.path.port}`;
      if (tag !== this.reportedPath) {
        this.reportedPath = tag;
        const current = this.path();
        for (const handler of this.pathHandlers) handler(current);
      }
    }
    const beforeSession = this.sessionBufferedAmount();
    const core = Array.isArray(state.buffered) ? new Map(state.buffered.map(([stream, bytes]) => [stream, bytes])) : null;
    if (currentPathSnapshot && typeof state.sendStalledMs === "number" && Number.isFinite(state.sendStalledMs) && state.sendStalledMs >= WEBRTC_DIRECT_STREAM_STALL_MS && this.directRouteStartedAt !== null && now() - this.directRouteStartedAt >= WEBRTC_DIRECT_STREAM_STALL_MS && !this.events.closed && !this.lastUnderlyingDirectUdp && this.webrtcDeviceId && this.owner.webrtcOverlay?.webrtcRoute(this.webrtcDeviceId) === "direct") {
      this.owner.webrtcOverlay.noteDirectStall(this.webrtcDeviceId);
    }
    for (const outgoing of [this.data, this.guardedData, this.control, ...this.lanes ? Object.values(this.lanes) : [], ...this.bodies]) {
      outgoing.core = outgoing.stream === null || !core ? 0 : core.get(outgoing.stream) ?? 0;
    }
    if (this.bodies.some((body) => body.ended && body.core === 0)) this.bodies = this.bodies.filter((body) => !body.ended || body.core > 0);
    this.notifySessionDrain(beforeSession);
    if (this.disposed) return;
    if (this.peerDrainDeadline && now() >= this.peerDrainDeadline) {
      this.peerDrainDeadline = 0;
      this.close();
    }
    if (this.closeDeadline && now() >= this.closeDeadline) {
      this.dispose();
      return;
    }
    for (const event of state.events) if (event.kind === "open") {
      if (this.streams.size >= 128) {
        this.close({ drain: false });
        return;
      }
      this.streams.set(event.stream, { kind: null, text: "" });
    }
    for (const chunk of state.data) {
      const stream = this.streams.get(chunk.stream);
      if (!stream) {
        this.close({ drain: false });
        return;
      }
      let data = chunk.data;
      if (stream.kind === null && data.length) {
        stream.kind = data[0];
        data = data.subarray(1);
      }
      if (stream.kind === DATA) {
        if (data.length) this.events.data(data, chunk.stream);
        continue;
      }
      if (stream.kind === SESSION_BODY_KIND && this.owner.enhanced) {
        if (!this.bodiesDeclared) {
          this.close({ drain: false });
          return;
        }
        stream.head ?? (stream.head = []);
        while (stream.key == null && data.length) {
          stream.head.push(data[0]);
          data = data.subarray(1);
          if (stream.head.length === 4) stream.key = new DataView(Uint8Array.from(stream.head).buffer).getUint32(0, false);
        }
        if (stream.key != null && data.length) this.sessionBody(stream.key, data);
        if (this.disposed) return;
        continue;
      }
      const lane = !this.owner.enhanced || stream.kind === null ? void 0 : LANE_BY_KIND.get(stream.kind);
      if (lane) {
        if (data.length) this.sessionData(lane, data);
        if (this.disposed) return;
        continue;
      }
      if (stream.kind === CONTROL) {
        if (data.length > AGENT_NET_WEBRTC_CONTROL_MAX_BYTES * 4) {
          this.close({ drain: false });
          return;
        }
        stream.text += decodeUtf8(data);
        for (let end = stream.text.indexOf("\n"); end >= 0; end = stream.text.indexOf("\n")) {
          if (end > AGENT_NET_WEBRTC_CONTROL_MAX_BYTES) {
            this.close({ drain: false });
            return;
          }
          this.onControl(stream.text.slice(0, end));
          stream.text = stream.text.slice(end + 1);
          if (this.disposed) return;
        }
        if (stream.text.length > AGENT_NET_WEBRTC_CONTROL_MAX_BYTES) {
          this.close({ drain: false });
          return;
        }
      } else if (stream.kind !== null) {
        this.close({ drain: false });
        return;
      }
    }
    for (const event of state.events) if (event.kind === "finish") {
      const stream = this.streams.get(event.stream);
      this.streams.delete(event.stream);
      if (stream?.kind === DATA) {
        if (this.endedInboundData.size >= 512) {
          const oldest = this.endedInboundData.values().next().value;
          if (oldest !== void 0) this.endedInboundData.delete(oldest);
        }
        this.endedInboundData.add(event.stream);
        if (!this.peerDataReset) {
          this.close();
          return;
        }
        if (this.peerControlEnded && !this.hasPendingInboundData()) {
          this.peerDrainDeadline = 0;
          this.close();
          return;
        }
      } else if (stream?.kind === CONTROL && this.peerDataReset) {
        this.peerControlEnded = true;
        if (!this.hasPendingInboundData()) {
          this.peerDrainDeadline = 0;
          this.close();
          return;
        }
        this.peerDrainDeadline || (this.peerDrainDeadline = now() + 2e3);
        this.owner.wake();
      }
      if (stream?.kind === SESSION_BODY_KIND && stream.key != null && this.owner.enhanced) {
        this.sessionBody(stream.key, null);
        if (this.disposed) return;
      }
    }
    for (const [address, rttUs] of state.probeRtts ?? []) {
      if (this.router && address && typeof rttUs === "number") this.router.onProbeRtt(address, "link" in address, rttUs);
    }
    if (!this.router && !this.events.closed && now() >= this.nextProbe) {
      if (this.nextProbe && this.path() === "relay") this.sendSupplement();
      this.nextProbe = now() + NATIVE_REPROBE_MS;
      const targets = pickNextCandidates(this.candidates, this.probedCandidates, PROBES_PER_ROUND);
      for (const address of targets) {
        void this.owner.call({ op: "probe", id: this.id, address }).catch(() => void 0);
      }
    }
  }
  markNetworkReset() {
    this.networkResetPending = true;
  }
  hasPendingInboundData() {
    for (const stream of this.streams.values()) {
      if (stream.kind === DATA || stream.kind === null) return true;
    }
    if (this.expectedCloseDataStreams) {
      for (const id of this.expectedCloseDataStreams) {
        if (!this.endedInboundData.has(id)) return true;
      }
    }
    return false;
  }
  onControl(line) {
    let value;
    try {
      value = JSON.parse(line);
    } catch {
      return;
    }
    if (value?.dataReset === true) {
      this.flushPendingGuarded("supported");
    } else if (this.peerDataResetState === "unknown" && value && typeof value === "object") {
      this.flushPendingGuarded("legacy");
    }
    if (Array.isArray(value?.closeDataStreams)) {
      this.expectedCloseDataStreams = new Set(
        value.closeDataStreams.filter((id) => typeof id === "number" && Number.isInteger(id) && id > 0).slice(0, 16)
      );
    }
    if (this.owner.enhanced && Array.isArray(value?.session) && value.session.includes(AGENT_NET_SESSION_V1) && !this.sessionCapable) {
      this.sessionCapable = true;
      this.peerSessionFeatures = value.session.filter((feature) => typeof feature === "string" && feature !== AGENT_NET_SESSION_V1 && feature.length <= 64).slice(0, 16);
      for (const handler of this.sessionCapableHandlers.splice(0)) handler();
    }
    const batch = value && this.exchange.read(value, (item) => this.owner.canProbe(item));
    if (batch) {
      const { append, candidates } = batch;
      if (this.router) {
        if (append) this.router.appendCandidates(candidates);
        else this.router.setCandidates(candidates);
      } else if (append) {
        this.candidates.push(...candidates);
      } else {
        this.candidates = prioritizeVpn(candidates, this.owner.localNetworkInfo());
        this.probedCandidates.clear();
        this.nextProbe = 0;
      }
    }
    if (value) {
      this.router?.onPeerPreference(value);
      if (!this.events.closed && this.webrtcDeviceId && this.webrtcPort && this.router) {
        this.owner.webrtcOverlay?.setRelayPreferred(
          this.webrtcDeviceId,
          this.router.effectivePreferRelay(),
          this.webrtcPort
        );
        this.owner.webrtcOverlay?.setDirectPreferred(
          this.webrtcDeviceId,
          this.router.effectivePreferDirect(),
          this.webrtcPort
        );
      }
    }
    if (value && typeof value === "object") {
      this.router?.onPeerRelayVia(value);
      const record = value;
      if (record.rtc !== void 0 || record.rtcSignal !== void 0) {
        if (!this.events.closed && this.webrtcDeviceId && this.webrtcPort) {
          this.owner.webrtcOverlay?.onControl(this.webrtcDeviceId, record, this.webrtcPort);
        } else if (!this.events.closed && this.earlyRtcControls.length < 8) {
          this.earlyRtcControls.push(record);
        }
      }
    }
  }
  pathMetrics(mode) {
    const isLink = Boolean(this.state?.path && "link" in this.state.path);
    const rtcRoute = isLink && this.webrtcDeviceId ? this.owner.webrtcOverlay?.webrtcRoute(this.webrtcDeviceId) ?? null : null;
    const webrtcRttMs = rtcRoute && this.webrtcDeviceId ? this.owner.webrtcOverlay?.rttMs(this.webrtcDeviceId) ?? null : null;
    const path = this.path();
    const coreRtt = (this.state?.rttUs ?? 0) > 0 ? this.state.rttUs / 1e3 : null;
    const base = this.router?.pathMetrics(mode) ?? {
      directRttMs: path === "direct" && !rtcRoute ? coreRtt : null,
      relayRttMs: path === "relay" && !rtcRoute ? coreRtt : null,
      preference: "auto"
    };
    if (rtcRoute === "direct") return { ...base, directRttMs: webrtcRttMs, directTransport: "webrtc", webrtcRttMs };
    if (rtcRoute === "turn") return { ...base, peerRelayVia: "webrtc", webrtcRttMs };
    return base;
  }
  setPathPreference(preference, retryWebRtc = false) {
    this.router?.setPathPreference(preference);
    if (!this.events.closed && this.webrtcDeviceId && this.webrtcPort && this.router) {
      this.owner.webrtcOverlay?.setRelayPreferred(
        this.webrtcDeviceId,
        this.router.effectivePreferRelay(),
        this.webrtcPort
      );
      this.owner.webrtcOverlay?.setDirectPreferred(
        this.webrtcDeviceId,
        this.router.effectivePreferDirect(),
        this.webrtcPort,
        retryWebRtc
      );
    }
  }
  onData(handler) {
    this.events.onData(handler);
  }
  onClose(handler) {
    this.events.onClose(handler);
  }
  path() {
    if (this.events.closed || !this.state?.path) return null;
    if ("link" in this.state.path) {
      return this.webrtcDeviceId && this.owner.webrtcOverlay?.webrtcRoute(this.webrtcDeviceId) === "direct" ? "direct" : "relay";
    }
    return "direct";
  }
  usesSharedRelay() {
    if (this.events.closed || !this.state?.path || !("link" in this.state.path)) return false;
    return !(this.webrtcDeviceId && this.owner.webrtcOverlay?.isActive(this.webrtcDeviceId));
  }
  directAddress() {
    return this.events.closed || !this.state?.path || "link" in this.state.path ? null : this.state.path;
  }
  onPathChange(handler) {
    this.pathHandlers.push(handler);
  }
  stats() {
    return this.events.closed || !this.state ? null : { srttUs: this.state.rttUs, sent: this.state.sent, received: this.state.received, rotations: this.state.rotations };
  }
  close(options) {
    if (this.disposed) return;
    if (options?.drain !== false) {
      this.scrubPendingGuarded();
    }
    this.events.close();
    if (options?.drain !== false) {
      this.closeDeadline || (this.closeDeadline = now() + 2e3);
      this.owner.wake();
      return;
    }
    this.dispose(false);
  }
  closeFromUnderlying() {
    if (this.disposed) return;
    this.dispose(true);
  }
  dispose(handoff = true) {
    if (this.disposed) return;
    const incompleteReplacements = [];
    if (handoff) {
      for (const outgoing of [this.data, this.guardedData]) {
        for (const item of outgoing.items) {
          if (item.offset >= item.bytes.length) continue;
          if (item.handoffOnDispose) {
            incompleteReplacements.push({ bytes: item.bytes, ...item.resend ? { resend: true } : {}, handoffOnClose: true });
          } else if (item.guard && !item.guard.isAuthorized()) {
            const replacement = item.guard.replacement;
            if (replacement && replacement.length > 0) {
              incompleteReplacements.push({ bytes: replacement, ...item.resend ? { resend: true } : {}, handoffOnClose: true });
            }
          }
        }
      }
    }
    const shouldHandoff = handoff && (this.pendingGuarded.length > 0 || incompleteReplacements.length > 0);
    this.disposed = true;
    this.router?.stop();
    if (this.webrtcDeviceId && this.webrtcPort) {
      this.owner.webrtcOverlay?.detachPeer(this.webrtcDeviceId, this.webrtcPort);
      this.webrtcPort = null;
    }
    for (const item of this.data.items) this.owner.release(item.bytes.length - item.offset);
    for (const item of this.guardedData.items) this.owner.release(item.bytes.length - item.offset);
    if (shouldHandoff) {
      this.handoffUnstartedPendingGuarded(true, incompleteReplacements);
    } else {
      if (this.pendingGuardedBytes > 0) {
        this.owner.release(this.pendingGuardedBytes);
        this.pendingGuardedBytes = 0;
      }
      this.pendingGuarded.length = 0;
    }
    for (const outgoing of [this.data, this.guardedData, this.control, ...this.lanes ? Object.values(this.lanes) : [], ...this.bodies]) {
      outgoing.items = [];
      outgoing.queued = 0;
    }
    this.bodies = [];
    this.sessionDrainHandlers.length = 0;
    this.streams.clear();
    this.earlySession = [];
    this.earlyBodies = [];
    this.events.close();
    this.owner.detach(this.id);
  }
};
var isPrivate = isPrivateCandidateAddress;

// ../../packages/maker-shared/src/errorRedaction.ts
var CERTIFICATE_CODES = /* @__PURE__ */ new Set([
  "CERT_HAS_EXPIRED",
  "CERT_NOT_YET_VALID",
  "CERT_REJECTED",
  "CERT_REVOKED",
  "CERT_CHAIN_TOO_LONG",
  "CERT_SIGNATURE_FAILURE",
  "CRL_HAS_EXPIRED",
  "CRL_NOT_YET_VALID",
  "CRL_SIGNATURE_FAILURE",
  "ERROR_IN_CERT_NOT_AFTER_FIELD",
  "ERROR_IN_CERT_NOT_BEFORE_FIELD",
  "ERROR_IN_CRL_LAST_UPDATE_FIELD",
  "ERROR_IN_CRL_NEXT_UPDATE_FIELD",
  "HOSTNAME_MISMATCH",
  "INVALID_CA",
  "INVALID_PURPOSE",
  "PATH_LENGTH_EXCEEDED",
  "UNABLE_TO_DECODE_ISSUER_PUBLIC_KEY",
  "UNABLE_TO_DECRYPT_CERT_SIGNATURE",
  "UNABLE_TO_DECRYPT_CRL_SIGNATURE",
  "UNABLE_TO_GET_CRL",
  "CERT_UNTRUSTED",
  "DEPTH_ZERO_SELF_SIGNED_CERT",
  "ERR_TLS_CERT_ALTNAME_INVALID",
  "SELF_SIGNED_CERT_IN_CHAIN",
  "UNABLE_TO_GET_ISSUER_CERT",
  "UNABLE_TO_GET_ISSUER_CERT_LOCALLY",
  "UNABLE_TO_VERIFY_LEAF_SIGNATURE"
]);
var CERTIFICATE_ERROR_MESSAGE = new RegExp(
  `\\b(?:${[...CERTIFICATE_CODES].join("|")}|unable to get local issuer certificate)\\b`,
  "i"
);
var ACP_SPEED_UNAVAILABLE_CODE = "[ACP_SPEED_UNAVAILABLE]";
var ACP_SPEED_NOT_OFFERED_MESSAGE = `${ACP_SPEED_UNAVAILABLE_CODE} The plugin engine does not offer`;
function redactSensitiveText(input) {
  if (!input) return input;
  let output = redactCredentialHeaderFields(input);
  output = output.replace(
    /((?:["']?)key(?:["']?)\s*(?:\([^)\r\n]{0,256}\)\s*)?(?:=|:)\s*)(?:sk|pk|rk)-[A-Za-z0-9][A-Za-z0-9._-]{6,}\b/gi,
    "$1[REDACTED_KEY]"
  );
  output = output.replace(
    /((?:["']?)(?:x-api-key|api[-_ ]?key|access[-_ ]?token|refresh[-_ ]?token|id[-_ ]?token|proxy[-_ ]?token|client[-_ ]?secret|received\s+api\s+key|key\s+hash|key|secret|password|passwd|token)(?:["']?)\s*(?:\([^)\r\n]{0,256}\)\s*)?(?:=|:)\s*)(?!\[REDACTED(?:_KEY)?\])(?:"[^"]*"|'[^']*'|<[^>]*>|Bearer\s+[A-Za-z0-9._~+/=-]+|[^\s,;}\]]+)/gi,
    "$1[REDACTED]"
  );
  output = output.replace(/\bBearer\s+[A-Za-z0-9._~+/=-]+/gi, "Bearer [REDACTED]");
  output = output.replace(/\b(?:sk|pk|rk)-[A-Za-z0-9][A-Za-z0-9._-]{6,}\b/g, "[REDACTED_KEY]");
  output = output.replace(
    /([?&](?:api[-_]?key|access[-_]?token|refresh[-_]?token|token)=)[^&#\s]+/gi,
    "$1[REDACTED]"
  );
  output = output.replace(/\baigw:(?!\[REDACTED\])[^\s"'`,;)\]}]+/gi, "aigw:[REDACTED]");
  return output;
}
var BILLING_CODES = [
  "credit_balance_exhausted",
  "organization_spend_limit_exceeded",
  "project_spend_limit_exceeded",
  "organization_usage_limit_exceeded",
  "insufficient_quota",
  "budget_exceeded",
  "insufficient_balance_error"
];
var billingCodes = new Set(BILLING_CODES);
function redactCredentialHeaderFields(input) {
  return redactHeaderFields(
    redactHeaderFields(input, ["www-authenticate", "authorization", "proxy-authorization"], true),
    ["set-cookie", "cookie"],
    false
  );
}
function redactHeaderFields(input, names, stopAtSemicolon) {
  let output = "";
  let copyFrom = 0;
  let cursor = 0;
  while (cursor < input.length) {
    const valueStart = matchHeaderField(input, cursor, names);
    if (valueStart === null) {
      cursor += 1;
      continue;
    }
    let boundary = valueStart;
    while (boundary < input.length && (!stopAtSemicolon || input[boundary] !== ";") && input[boundary] !== "\r" && input[boundary] !== "\n") {
      boundary += 1;
    }
    output += input.slice(copyFrom, valueStart);
    output += "[REDACTED]";
    copyFrom = boundary;
    cursor = boundary;
  }
  return copyFrom === 0 ? input : output + input.slice(copyFrom);
}
function matchHeaderField(input, start, names) {
  const quote = input[start];
  const quoted = quote === '"' || quote === "'";
  const nameStart = quoted ? start + 1 : start;
  const maxNameLength = names.reduce((max, candidate) => Math.max(max, candidate.length), 0);
  const lower = input.slice(nameStart, nameStart + maxNameLength).toLowerCase();
  const name = names.find((candidate) => lower.startsWith(candidate)) ?? null;
  if (!name) return null;
  let cursor = nameStart + name.length;
  if (quoted) {
    if (input[cursor] !== quote) return null;
    cursor += 1;
  }
  while (/\s/.test(input[cursor] ?? "")) cursor += 1;
  if (input[cursor] === "(") {
    let closing = -1;
    for (let offset = 1; offset <= 256 && cursor + offset < input.length; offset += 1) {
      if (input[cursor + offset] === ")") {
        closing = cursor + offset;
        break;
      }
    }
    if (closing < 0) return null;
    cursor = closing + 1;
    while (/\s/.test(input[cursor] ?? "")) cursor += 1;
  }
  if (input[cursor] !== "=" && input[cursor] !== ":") return null;
  cursor += 1;
  while (/\s/.test(input[cursor] ?? "")) cursor += 1;
  return cursor;
}
var MCP_AUTO_BLOCK_REASONS = new Map([
  ...[
    "File-write review needs a concrete destination path.",
    "Command review needs concrete command text.",
    "Network review needs a concrete destination or query.",
    "Unknown actions cannot be reviewed without concrete action details.",
    "File-change review needs concrete paths."
  ].map((reason) => [reason, "MISSING_EVIDENCE"]),
  ["User instructions changed; retry against the current request.", "INSTRUCTIONS_CHANGED"],
  ["User instructions changed; retry against the latest authorization.", "INSTRUCTIONS_CHANGED"],
  ["Current user instructions are not synchronized with task history; automatic authorization is blocked.", "INSTRUCTIONS_CHANGED"],
  ["Directory permissions changed; retry with the current scope.", "PERMISSIONS_CHANGED"],
  ["Delegated authorization changed; retry against the current scope.", "AUTHORIZATION_CHANGED"],
  ["Plugin or task Auto authorization is no longer active.", "AUTHORIZATION_INACTIVE"],
  ["No user request authorizes this action; only reads may run without one.", "NO_USER_AUTHORIZATION"],
  ["Team plan exceeds the supported size; automatic authorization is blocked.", "PLAN_TOO_LARGE"],
  ["Coordinator does not match its registered route.", "PLAN_MISMATCH"],
  ["Worker does not match the active registered plan.", "PLAN_MISMATCH"],
  ["Task working directory changed.", "WORKING_DIRECTORY_CHANGED"],
  ["Host-registered delegated task scope is missing or invalid.", "DELEGATION_MISSING"]
]);
function providerGroupCoolingModel(value) {
  if (typeof value !== "string" || value.length > 512 || /[\p{C}\p{Zl}\p{Zp}{}]/u.test(value)) return void 0;
  const model = value.trim();
  return model && redactSensitiveText(model) === model ? model : void 0;
}

// ../../packages/agent-net/src/sharingInvitation.ts
var prefix2 = "an2.";
function server(value) {
  try {
    const url = new URL(value);
    if (url.username || url.password || url.search || url.hash || url.protocol !== "https:" && !(url.protocol === "http:" && ["127.0.0.1", "localhost", "[::1]"].includes(url.hostname))) return null;
    return url.origin + url.pathname.replace(/\/+$/, "");
  } catch {
    return null;
  }
}
function valid(value) {
  if (!value || typeof value !== "object" || Array.isArray(value)) return false;
  const r = value;
  const id = (v) => typeof v === "string" && ID_PATTERN2.test(v);
  return Object.keys(r).length === 8 && (r.v === 2 || r.v === 3 && typeof r.networkId === "string" && r.networkId.startsWith("private:")) && (r.kind === "shared-task" || r.kind === "provider-share" || r.kind === "device-share") && typeof r.invitation === "string" && /^[A-Za-z0-9_-]{43}$/.test(r.invitation) && id(r.networkId) && id(r.resourceId) && id(r.hostDeviceId) && typeof r.rootPublicKey === "string" && KEY_PATTERN.test(r.rootPublicKey) && /[AEIMQUYcgkosw048]$/.test(r.rootPublicKey) && (r.region === "cn" || r.region === "global");
}
function encodeAgentNetSharingInvitation(receipt) {
  if (!valid(receipt)) throw new Error("INVALID_AGENT_NET_SHARING_INVITATION");
  return prefix2 + toBase64Url(utf8(JSON.stringify(receipt)));
}
function decodeAgentNetSharingInvitation(value) {
  if (!value.startsWith(prefix2) || value.length > 4096) return null;
  try {
    const r = JSON.parse(decodeUtf8(fromBase64Url(value.slice(prefix2.length))));
    return valid(r) ? r : null;
  } catch {
    return null;
  }
}
function buildAgentNetSharingInvitation(receipt, base, app = "cindy") {
  const target = server(base);
  if (!target || !["cindy", "cindycn", "cindydev"].includes(app)) throw new Error("SECURE_SHARING_INVITATION_REQUIRED");
  return target + "/api/agent-net/" + receipt.kind + "/join#" + encodeAgentNetSharingInvitation(receipt) + (app === "cindy" ? "" : "?app=" + app);
}
function parseAgentNetSharingInvitation(input, expectedKind) {
  if (input.length > 8192) return null;
  try {
    let url;
    const trimmed = input.trim();
    if (/^cindy(?:cn|dev)?:\/\//.test(trimmed)) url = new URL(trimmed);
    else {
      const links = trimmed.match(/https?:\/\/[^\s<>"'，。！？、（）「」“”‘’\[\])]+/g)?.filter((value) => {
        try {
          return /\/api\/agent-net\/(shared-task|provider-share|device-share)\/join$/.test(new URL(value.replace(/[.,;!?]+$/, "")).pathname);
        } catch {
          return false;
        }
      });
      if (links?.length !== 1) return null;
      url = new URL(links[0].replace(/[.,;!?]+$/, ""));
    }
    if (url.username || url.password) return null;
    let encoded, base, kind;
    if (["cindy:", "cindycn:", "cindydev:"].includes(url.protocol)) {
      if (url.hash || url.port || [...url.searchParams.keys()].some((key2) => key2 !== "invitation" && key2 !== "server") || url.searchParams.getAll("invitation").length !== 1 || url.searchParams.getAll("server").length !== 1) return null;
      if (url.host === "shared-task" && url.pathname === "/join" || url.host === "shared-session" && !url.pathname) kind = "shared-task";
      else if (url.host === "device-share" && url.pathname === "/join") kind = "device-share";
      else if (url.host === "provider-share" && url.pathname === "/join") kind = "provider-share";
      else return null;
      encoded = url.searchParams.get("invitation");
      base = server(url.searchParams.get("server"));
    } else {
      const match = /\/api\/agent-net\/(shared-task|provider-share|device-share)\/join$/.exec(url.pathname);
      if (!match || url.search) return null;
      kind = match[1];
      const [value, hint, extra] = url.hash.slice(1).split("?");
      if (extra !== void 0 || hint !== void 0 && !/^app=(cindy|cindycn|cindydev)$/.test(hint)) return null;
      encoded = value;
      base = server(url.origin + url.pathname.slice(0, -match[0].length));
    }
    const receipt = decodeAgentNetSharingInvitation(encoded);
    return base && receipt?.kind === kind && (!expectedKind || kind === expectedKind) ? { server: base, receipt } : null;
  } catch {
    return null;
  }
}

// native/portable/host.ts
function createInvokeTransfers(gunzip) {
  const cache = new InvokeResultCache({
    gunzipBase64() {
      throw new Error("ASYNC_INVOKE_GUNZIP_REQUIRED");
    },
    gunzipBase64Async: gunzip
  });
  return {
    clear: () => cache.clear(),
    prepare(peer, channel, args, withoutBase) {
      if (channel !== "local-db:sessions:list" && channel !== "maker:remote-resources:list") return void 0;
      const request = cache.prepare(peer, { channel, args }, withoutBase);
      return {
        transfer: request.payload.transfer,
        decode: async (result) => await request.decode(result),
        retryWithoutBase: () => request.retryWithoutBase()
      };
    }
  };
}
var sanitizeCandidateIps = (raw) => {
  const out = [];
  const seen = /* @__PURE__ */ new Set();
  for (const item of raw) {
    const ip = typeof item === "string" ? item.trim().split("%")[0] : "";
    if (!ip || seen.has(ip)) continue;
    if (isIpv4Literal(ip)) {
      if (ip === "0.0.0.0" || ip.startsWith("127.") || ip.startsWith("169.254.")) continue;
      seen.add(ip);
      out.push(ip);
    } else if (ip.includes(":") && isUsableIpv6Candidate(ip)) {
      seen.add(ip);
      out.push(ip);
    }
  }
  return out;
};
async function connect(configText, host) {
  if (typeof globalThis.URL !== "function") globalThis.URL = class {
    constructor(value) {
      Object.assign(this, JSON.parse(host.parseUrl(value)));
    }
  };
  const config = JSON.parse(configText);
  const assertCurrent = () => host.check();
  let closed = false;
  const guard = () => {
    if (closed) throw new Error("AGENT_NET_CLOSED");
    assertCurrent();
  };
  const command = (input) => {
    guard();
    const reply = JSON.parse(host.command(JSON.stringify(input)));
    if (!reply.ok) throw new Error(reply.code || "AGENT_NET_ENGINE_FAILED");
    return reply.value;
  };
  const engine = {
    command: async (input) => command(input),
    assertCurrent: guard,
    destroy: async () => host.destroy()
  };
  const identity = command({ op: "identity" });
  const verifyCertificate = (root, certificate, now2 = Date.now()) => certificatePolicyValid(certificate, now2) && command({ op: "verify", key: root, text: certificatePayload(certificate), signature: certificate.signature }) === true;
  const sockets = /* @__PURE__ */ new Set();
  const createWebSocket = (url, headers) => {
    const ws = {
      readyState: 0,
      bufferedAmount: 0,
      binaryType: "arraybuffer",
      onmessage: null,
      onerror: null,
      onclose: null,
      send(data) {
        guard();
        wire.send(typeof data === "string" ? data : toBase64Url(data), typeof data !== "string");
      },
      close() {
        sockets.delete(wire);
        wire.close();
      }
    };
    const wire = host.socket(url, JSON.stringify(headers), {
      open() {
        ws.readyState = 1;
      },
      message(data, binary) {
        if (!closed) ws.onmessage?.({ data: binary ? fromBase64Url(data).buffer : data });
      },
      error(status) {
        ws.onerror?.({ message: status === 401 || status === 403 ? "HTTP " + status : "AGENT_NET_NETWORK_ERROR" });
      },
      close(code) {
        ws.readyState = 3;
        ws.onclose?.({ code });
      }
    });
    sockets.add(wire);
    return ws;
  };
  const fetch2 = async (url, init = {}) => {
    guard();
    if (init.signal?.aborted) throw new Error("AGENT_NET_CANCELLED");
    const binary = init.body instanceof Uint8Array;
    const result = JSON.parse(await host.binaryRequest(
      url,
      init.method || "GET",
      JSON.stringify(init.headers || {}),
      binary ? toBase64Url(init.body) : init.body || "",
      binary
    ));
    guard();
    const bytes = fromBase64Url(result.body);
    return {
      ok: result.status >= 200 && result.status < 300,
      status: result.status,
      headers: { get(name) {
        const key2 = Object.keys(result.headers || {}).find((k) => k.toLowerCase() === name.toLowerCase());
        return key2 ? result.headers[key2] : null;
      } },
      json: async () => JSON.parse(new TextDecoder().decode(bytes)),
      arrayBuffer: async () => bytes.buffer
    };
  };
  const client = new PortableAgentNetClient(config.baseUrl, {
    identity,
    sign: async (text2) => command({ op: "sign", text: text2 }),
    random: async () => command({ op: "random" })
  }, config.certificate, config.rootPublicKey, {
    assertCurrent: guard,
    sha256: (bytes) => host.sha256(toBase64Url(bytes)),
    verifyCertificate,
    createWebSocket,
    fetch: fetch2,
    ownerPinnedHttp: true,
    relayUdpEnabled: () => true
  });
  let transport;
  let socket;
  let relayRetrying = false;
  const reachability = () => host.reachabilityChanged?.();
  try {
    socket = await AgentNetSocket.openWithBindings({
      client,
      userId: config.accountId,
      assertCurrent: guard,
      lanDiscovery: !!host.createLan,
      onIdentityRefused: (reason) => {
        host.identityRefused?.(reason);
      },
      onRelayConnected: () => {
        relayRetrying = false;
        host.relayConnected?.();
        reachability();
      },
      onRelayConnectFailed: () => {
        relayRetrying = true;
        reachability();
      },
      onPeerDialSlow: reachability,
      onPeerDial: reachability,
      onPathChanged: reachability,
      bindings: {
        createDiscovery: (options) => ry(options, command, guard, host.createLan),
        verifyCertificate,
        // Mobile's createTransport with Agent-Net on (agentNetRuntime.ts): the enhanced transport with UDP, and the relay's
        // UDP server once /api/agent-net/info names it; until then, and whenever UDP fails, datagrams stay on the WebSocket.
        createTransport: async (options) => {
          transport = await NativeTransport.create(
            engine,
            {
              ...options,
              resolveUdpServerCandidates: (server2) => resolveUdpServerCandidatesPortable(server2, {
                systemLookup: async (address) => (await host.resolveRelayAddresses(address))[0] ?? null,
                systemLookupAll: (address) => host.resolveRelayAddresses(address)
              })
            },
            async () => sanitizeCandidateIps(JSON.parse(await host.localAddresses())),
            true
          );
          const created = transport;
          if (created.supports("stun") || created.supports("relay-udp-v2")) {
            void host.request(config.baseUrl + "/api/agent-net/info", "GET", "{}", "").then((text2) => {
              guard();
              const reply = JSON.parse(text2);
              syncAgentNetClockOffset(config.baseUrl, extractDateHeader(reply.headers));
              const server2 = reply.status === 200 && reply.body ? agentNetStunServer(config.baseUrl, JSON.parse(reply.body)) : null;
              if (server2) return created.configureUdpServer(server2);
            }).catch(() => void 0);
          }
          return created;
        }
      }
    });
    const directReads = createDirectReadWatch(
      (deviceId) => socket.pathTo(deviceId),
      (deviceId) => socket.directStalled(deviceId)
    );
    socket.on("message", (event) => host.message(typeof event === "string" ? event : event.toString()));
    socket.on("close", (code) => {
      directReads.clear();
      host.close(code || 1006);
    });
    socket.on("error", () => host.error());
    return {
      watchRead: directReads.watchRead,
      isSlow(deviceId) {
        if (closed || !socket.knowsPeer(deviceId) || socket.pathTo(deviceId) !== null) return false;
        return socket.isRetryingPeer(deviceId) || relayRetrying && !socket.relayConnected() && socket.supports(deviceId);
      },
      peerSnapshot(deviceId) {
        const snapshot = closed ? null : socket.peerSnapshot(deviceId, "passive");
        return snapshot ? { path: snapshot.path, rttMs: snapshot.rttMs } : null;
      },
      send(text2, beforeSend) {
        guard();
        if (!beforeSend) return socket.send(text2);
        beforeSend();
        socket.sendGuarded(text2, { replacement: null, isAuthorized: () => {
          try {
            guard();
            beforeSend();
            return true;
          } catch {
            return false;
          }
        } });
      },
      async direct(device, bytes, originalName, mimeType, sha256, invoke, current, progress) {
        guard();
        return directAttachment(
          socket,
          device,
          bytes,
          { size: bytes.length, originalName, mimeType, sha256 },
          (request, check2) => invoke(device, request, () => {
            guard();
            check2();
          }),
          current,
          progress,
          (path, code) => host.attachmentRoute?.(path, code)
        );
      },
      // Mobile's notifyMobileAgentNetNetworkChanged (agentNetRuntime.ts): a route change (lost and back, Wi-Fi <-> cellular) also
      // replaces the relay connection; both gather this phone's candidates again.
      networkChanged(routeChanged) {
        guard();
        if (routeChanged) socket.replaceRelayConnection();
        else socket.networkChanged({ resetWebRtcBackoff: false });
      },
      async upload(deviceId, encoded, contentType, sha256, current, onProgress) {
        const check2 = () => {
          guard();
          current();
        };
        check2();
        const bytes = fromBase64Url(encoded);
        if (bytes.length > 30 * 1024 * 1024) throw new Error("ATTACHMENT_TOO_LARGE");
        const directory = await client.directory();
        check2();
        const recipient = directory.find((item) => item.certificate.deviceId === deviceId);
        if (!recipient) throw new Error("AGENT_NET_MEDIA_PEER_UNAVAILABLE");
        const result = await uploadNativeMedia(
          client,
          engine,
          deviceId,
          recipient.certificate.transportKey,
          bytes.length,
          async (offset, length) => bytes.slice(offset, offset + length),
          { assertCurrent: check2, onProgress }
        );
        check2();
        if (result.sha256 !== sha256) throw new Error("INVALID_MEDIA_HASH");
        return buildAgentNetMediaKey({ slot: config.relayId, networkId: config.certificate.networkId, id: result.id, headerSha256: result.headerSha256, contentType });
      },
      async download(key2) {
        guard();
        const ref = parseAgentNetMediaKey(key2);
        if (!ref || ref.slot !== config.relayId || ref.networkId !== config.certificate.networkId || ref.grantId || ref.sharedTask)
          throw new Error("AGENT_NET_MEDIA_SCOPE_MISMATCH");
        const reader = await openNativeMediaReader(client, engine, ref.id, ref.headerSha256, { assertCurrent: guard });
        try {
          if (reader.size > 30 * 1024 * 1024) throw new Error("ATTACHMENT_TOO_LARGE");
          const output = new Uint8Array(reader.size);
          await reader.read(0, reader.size - 1, async (bytes, offset) => {
            output.set(bytes, offset);
          });
          guard();
          return "data:" + ref.contentType + ";base64," + toBase64Url(output).replace(/-/g, "+").replace(/_/g, "/");
        } finally {
          await reader.close();
        }
      },
      async deleteMedia(key2) {
        const ref = parseAgentNetMediaKey(key2);
        if (!ref || ref.slot !== config.relayId || ref.networkId !== config.certificate.networkId) throw new Error("AGENT_NET_MEDIA_SCOPE_MISMATCH");
        await client.request("DELETE", "/media/" + encodeURIComponent(ref.id));
      },
      close() {
        if (closed) return;
        directReads.clear();
        socket.close();
        sockets.forEach((wire) => wire.close());
        sockets.clear();
        host.destroy();
        closed = true;
      },
      async request(method, resource, body) {
        guard();
        return JSON.stringify(await client.request(method, resource, body ? JSON.parse(body) : void 0));
      },
      async directory() {
        guard();
        const devices = await client.directory();
        return JSON.stringify(devices);
      }
    };
  } catch (error) {
    socket?.close();
    sockets.forEach((wire) => wire.close());
    sockets.clear();
    await engine.destroy();
    closed = true;
    throw error;
  }
}
function accountOffers(value) {
  return JSON.stringify(parseRelayAccountOffers(JSON.parse(value)));
}
function accountBoard(value, now2) {
  return JSON.stringify(parseRelayAccountJoinBoard(JSON.parse(value), now2));
}
function editAccountBoard(value, now2, deviceId, requestId, request) {
  const board = parseRelayAccountJoinBoard(JSON.parse(value), now2);
  if (request) {
    board.requests[deviceId] = JSON.parse(request);
    delete board.invites[deviceId];
  } else {
    if (board.requests[deviceId]?.requestId === requestId) delete board.requests[deviceId];
    if (board.invites[deviceId]?.requestId === requestId) delete board.invites[deviceId];
  }
  return JSON.stringify(serializeRelayAccountJoinBoard(board));
}
function installUrlParser(parse, query) {
  if (typeof globalThis.URLSearchParams !== "function") globalThis.URLSearchParams = class {
    constructor(value) {
      this.values = JSON.parse(query(String(value)));
    }
    get(key2) {
      return Object.prototype.hasOwnProperty.call(this.values, key2) ? this.values[key2] : null;
    }
  };
  if (typeof globalThis.URL !== "function") globalThis.URL = class {
    constructor(value) {
      Object.assign(this, JSON.parse(parse(value)));
    }
  };
}
function listingFlightKey(channel, args) {
  const normalized = normalizeRemoteListingArgsKey(channel, args, { allowedChannels: CONTROLLER_COALESCIBLE_LISTING_CHANNELS });
  return normalized && !normalized.fresh ? normalized.key : "";
}
function providerShareDeepLink(input) {
  try {
    const url = new URL(input);
    const custom = ["cindy:", "cindycn:", "cindydev:"].includes(url.protocol);
    const web = url.protocol === "https:" || url.protocol === "http:";
    if (!(custom && url.host === "provider-share") && !(web && url.pathname.endsWith("/provider-share/join"))) return null;
    const app = url.protocol === "cindycn:" || input.endsWith("?app=cindycn") ? "cindycn" : url.protocol === "cindydev:" || input.endsWith("?app=cindydev") ? "cindydev" : "cindy";
    const encrypted = parseAgentNetSharingInvitation(input, "provider-share");
    if (encrypted) return buildAgentNetSharingInvitation(encrypted.receipt, encrypted.server, app);
    const parsed = custom ? parseProviderShareInvitationIntent(input) : parseProviderShareLink(input);
    return parsed ? buildProviderShareLink(parsed.invitation, parsed.server, app) : "";
  } catch {
    return null;
  }
}
export {
  PROVIDER_SHARE_LINK_TTL_MS,
  accountBoard,
  accountOffers,
  connect,
  createInvokeTransfers,
  editAccountBoard,
  installUrlParser,
  isControllerCoalescibleListingChannel,
  isViewPackageBlockRequest,
  listingFlightKey,
  parseRelayAccountJoinBoard,
  parseRelayAccountOffers,
  providerGroupCoolingModel,
  providerShareDeepLink,
  resolveInvokePriority,
  serializeRelayAccountJoinBoard
};
