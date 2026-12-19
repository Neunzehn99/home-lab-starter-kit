// Contract for local fixes (Working with Claude, "Fixing a kit script on your hardware"):
//   Changes: with apply only: adds this home lab's entries to Claude Desktop's config file, after a
//     timestamped backup next to it, written atomically (temporary file, then swapped in).
//   Never: change, rename or remove an existing entry or any other setting; write while Claude Desktop runs;
//     print the config file's values (show and dry-run print its structure only); write on a name clash.
// claude-config.js: this home lab's Claude Desktop entries ({{PI_HOST}}-home-assistant, {{PI_HOST}}-report),
// for the modules chosen in Phase 1. macOS JavaScript for Automation, no extra tools. Setup note 09.
//   osascript -l JavaScript claude-config.js show
//   osascript -l JavaScript claude-config.js dry-run [--uv <path of uv>]
//   osascript -l JavaScript claude-config.js apply   [--uv <path of uv>]
// Option --config <file> reads and writes another file (tests); default
// ~/Library/Application Support/Claude/claude_desktop_config.json. show: the structure (top-level keys; per
// server its command, arguments with paths shortened to the last part, env key names). dry-run: what apply
// would do, then the merged structure; changes nothing. apply: Claude Desktop must be quit first. A missing
// or empty file counts as {}. Exit 1 on a clash or an error.
var MODULES = " {{MODULES}} ";
var HA_NAME = "{{PI_HOST}}-home-assistant";
var REPORT_NAME = "{{PI_HOST}}-report";
var TEMPLATE = "claude_desktop_config_macos.json";

// ---- I/O: JXA on the Mac; tests pass their own object as IO_SHIM
function jxaIO() {
  ObjC.import("Foundation"); ObjC.import("AppKit"); ObjC.import("stdlib");
  var fm = $.NSFileManager.defaultManager;
  return {
    out: function (s) { $.NSFileHandle.fileHandleWithStandardOutput.writeData($(s + "\n").dataUsingEncoding($.NSUTF8StringEncoding)); },
    exit: function (c) { $.exit(c); },
    home: function () { return $.NSHomeDirectory().js; },
    scriptDir: function () {
      var a = ObjC.deepUnwrap($.NSProcessInfo.processInfo.arguments);
      for (var i = 0; i < a.length; i++) if (/claude-config\.js$/.test(a[i])) {
        var p = a[i].charAt(0) === "/" ? a[i] : fm.currentDirectoryPath.js + "/" + a[i];
        return $(p).stringByStandardizingPath.stringByDeletingLastPathComponent.js;
      }
      return fm.currentDirectoryPath.js;
    },
    exists: function (p) { return fm.fileExistsAtPath(p); },
    read: function (p) { var s = $.NSString.stringWithContentsOfFileEncodingError(p, $.NSUTF8StringEncoding, null); return s.isNil() ? null : s.js; },
    copy: function (a, b) { return fm.copyItemAtPathToPathError(a, b, null); },
    writeAtomic: function (p, s) { return $(s).writeToFileAtomicallyEncodingError(p, true, $.NSUTF8StringEncoding, null); },
    claudeRunning: function () {   // names of the running apps that count as Claude Desktop ("" if none)
      var apps = $.NSWorkspace.sharedWorkspace.runningApplications, found = [];
      for (var i = 0; i < apps.count; i++) {
        var a = apps.objectAtIndex(i), n = a.localizedName.isNil() ? "" : a.localizedName.js, b = a.bundleIdentifier.isNil() ? "" : a.bundleIdentifier.js;
        if (n === "Claude" || /^com\.anthropic\./.test(b)) found.push(n + (b ? " (" + b + ")" : ""));
      }
      return found.join(", ");
    },
    stamp: function () { var f = $.NSDateFormatter.alloc.init; f.dateFormat = "yyyyMMdd-HHmmss"; return f.stringFromDate($.NSDate.date).js; }
  };
}

// ---- logic (no I/O)
function shortPath(s) {
  s = String(s);
  var m = /^([a-z][a-z0-9+.-]*:\/\/[^\/]+)/.exec(s);
  if (m) return m[1] + "/...";   // URL paths hidden: an MCP URL can carry a secret path
  if (/[\\\/]/.test(s)) return ".../" + s.split(/[\\\/]/).pop();
  return s;
}
function isObj(o) { return o !== null && typeof o === "object" && !Array.isArray(o); }
function structure(cfg, title) {
  var l = [title], top = Object.keys(cfg);
  l.push("   top-level keys: " + (top.length ? top.join(", ") : "(none)"));
  if (!isObj(cfg.mcpServers)) { l.push("   mcpServers: (none)"); return l; }
  var names = Object.keys(cfg.mcpServers);
  l.push("   mcpServers: " + names.length);
  names.forEach(function (n) {
    var e = cfg.mcpServers[n], s = "   - " + n + ":";
    if (!isObj(e)) { l.push(s + " (not an object)"); return; }
    if ("command" in e) s += " command " + shortPath(e.command);
    if ("args" in e) s += "; args " + [].concat(e.args).map(shortPath).join(" ");
    if ("url" in e) s += "; url " + shortPath(e.url);
    if ("env" in e && isObj(e.env)) s += "; env keys " + Object.keys(e.env).join(", ");
    var other = Object.keys(e).filter(function (k) { return ["command", "args", "url", "env"].indexOf(k) < 0; });
    if (other.length) s += "; other keys " + other.join(", ");
    l.push(s);
  });
  return l;
}
// plan(cfg, add) -> {lines, clash, todo}; add = [[name, entry], ...]
function plan(cfg, add) {
  var r = { lines: [], clash: 0, todo: [] };
  add.forEach(function (a) {
    var n = a[0], e = a[1];
    if (Object.prototype.hasOwnProperty.call(cfg.mcpServers, n)) {
      if (JSON.stringify(cfg.mcpServers[n]) === JSON.stringify(e)) r.lines.push("   " + n + ": already present (identical), left as it is");
      else { r.lines.push("   " + n + ": CLASH: an entry with this name exists and differs; nothing will be written"); r.clash++; }
    } else { r.lines.push("   " + n + ": will be added"); r.todo.push(a); }
  });
  return r;
}

function run(argv) {
  var io = (typeof IO_SHIM !== "undefined") ? IO_SHIM : jxaIO();
  function say(s) { io.out(s); }
  function fail(m) { say("ERROR: " + m); io.exit(1); throw new Error("exit"); }
  function readJson(p) {
    if (!io.exists(p)) return {};
    var t = io.read(p);
    if (t === null) fail("cannot read " + p);
    if (t.trim() === "") return {};
    var o;
    try { o = JSON.parse(t); } catch (e) { fail(p + " is not valid JSON: " + e.message); }
    if (!isObj(o)) fail(p + " does not hold a JSON object");
    return o;
  }
  var mode = argv[0], uv = "", config = io.home() + "/Library/Application Support/Claude/claude_desktop_config.json";
  for (var i = 1; i < argv.length; i++) {
    if (argv[i] === "--uv" && i + 1 < argv.length) uv = argv[++i];
    else if (argv[i] === "--config" && i + 1 < argv.length) config = argv[++i];
    else fail("unknown argument " + argv[i]);
  }
  if (["show", "dry-run", "apply"].indexOf(mode) < 0) fail("first argument: show, dry-run or apply");
  var cfg = readJson(config);
  if (mode === "show") { structure(cfg, "Config: " + config).forEach(say); return; }

  var want = [];
  if (MODULES.indexOf(" claude-ha ") >= 0) want.push(HA_NAME);
  if (MODULES.indexOf(" reports ") >= 0) want.push(REPORT_NAME);
  if (!want.length) fail("neither claude-ha nor reports was chosen: nothing to add (skip Phase 9)");
  var tplPath = io.scriptDir() + "/" + TEMPLATE, tpl = readJson(tplPath);
  if (!isObj(tpl.mcpServers)) fail(tplPath + " has no mcpServers");
  var add = want.map(function (n) {
    var e = tpl.mcpServers[n];
    if (!isObj(e)) fail(tplPath + " has no entry " + n);
    if (e.command === "UV_EXE") {
      if (!uv) fail("the " + n + " entry needs the path of uv: add --uv \"$(command -v uv)\"");
      if (!io.exists(uv)) fail("uv not found at " + uv);
      e.command = uv;
    }
    return [n, e];
  });
  if (!("mcpServers" in cfg)) cfg.mcpServers = {};
  if (!isObj(cfg.mcpServers)) fail("mcpServers in " + config + " is not a JSON object");
  var p = plan(cfg, add);
  p.lines.forEach(say);
  if (p.clash) fail("name clash: stop and ask (an existing entry is never changed)");
  p.todo.forEach(function (a) { cfg.mcpServers[a[0]] = a[1]; });
  if (mode === "dry-run") { structure(cfg, "After apply (dry run, nothing written):").forEach(say); return; }

  var running = io.claudeRunning();
  if (running) fail("Claude Desktop is still running (" + running + "): quit it completely (Claude menu, Quit Claude), wait a few seconds until it has closed, then run this box again");
  if (!p.todo.length) { structure(cfg, "Nothing to add; config unchanged:").forEach(say); return; }
  var dir = config.replace(/\/[^\/]*$/, "");
  if (!io.exists(dir)) fail("folder not found: " + dir);
  if (io.exists(config)) {
    var bak = config + ".bak-" + io.stamp();
    if (!io.copy(config, bak)) fail("backup failed; nothing changed");
    say("   backup: " + bak.split("/").pop());
  }
  var json = JSON.stringify(cfg, null, 2) + "\n";
  JSON.parse(json);
  if (!io.writeAtomic(config, json)) fail("writing " + config + " failed; the backup is unchanged");
  var check = readJson(config);
  add.forEach(function (a) { if (!isObj(check.mcpServers) || !(a[0] in check.mcpServers)) fail("after writing, " + a[0] + " is missing: restore the backup"); });
  structure(check, "Written: " + config).forEach(say);
  return;
}
