#!/usr/bin/env python3
import ast
import configparser
import glob
import math
import operator
import os
import re
import signal
import subprocess
import sys
import urllib.parse

from PyQt6.QtCore import QMetaObject, QObject, Qt, QUrl, Q_ARG, pyqtClassInfo, pyqtProperty, pyqtSignal, pyqtSlot
from PyQt6.QtDBus import QDBusAbstractAdaptor, QDBusConnection
from PyQt6.QtGui import QGuiApplication
from PyQt6.QtQml import QQmlApplicationEngine
from PyQt6.QtWidgets import QApplication

SERVICE = "org.twilight.Spotlight"
PATH = "/Spotlight"
ICON_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "icons")

_OPS = {
    ast.Add: operator.add,
    ast.Sub: operator.sub,
    ast.Mult: operator.mul,
    ast.Div: operator.truediv,
    ast.FloorDiv: operator.floordiv,
    ast.Mod: operator.mod,
    ast.Pow: operator.pow,
    ast.USub: operator.neg,
    ast.UAdd: operator.pos,
}
_FUNCS = {
    "sqrt": math.sqrt, "sin": math.sin, "cos": math.cos, "tan": math.tan,
    "log": math.log, "log10": math.log10, "abs": abs, "round": round,
    "ceil": math.ceil, "floor": math.floor, "pi": math.pi, "e": math.e,
}


def icon_uri(name):
    return "file://" + os.path.join(ICON_DIR, name)


def safe_eval_math(expr):
    s = expr.strip()
    if not s:
        return None
    m = re.match(r"^\s*([0-9.]+)\s*%\s*of\s*([0-9.]+)\s*$", s, re.I)
    if m:
        val = (float(m.group(1)) / 100.0) * float(m.group(2))
        return f"{val:g}"
    if not re.search(r"[0-9]", s) or not re.search(r"[+\-*/^%()]", s):
        return None
    s = s.replace("^", "**")
    try:
        tree = ast.parse(s, mode="eval")
    except Exception:
        return None

    def _ev(node):
        if isinstance(node, ast.Expression):
            return _ev(node.body)
        if isinstance(node, ast.Constant) and isinstance(node.value, (int, float)):
            return node.value
        if isinstance(node, ast.Name) and node.id in _FUNCS and isinstance(_FUNCS[node.id], (int, float)):
            return _FUNCS[node.id]
        if isinstance(node, ast.BinOp) and type(node.op) in _OPS:
            a, b = _ev(node.left), _ev(node.right)
            if isinstance(node.op, ast.Pow) and abs(b) > 1000:
                raise ValueError("exp too large")
            return _OPS[type(node.op)](a, b)
        if isinstance(node, ast.UnaryOp) and type(node.op) in _OPS:
            return _OPS[type(node.op)](_ev(node.operand))
        if isinstance(node, ast.Call) and isinstance(node.func, ast.Name) and node.func.id in _FUNCS:
            fn = _FUNCS[node.func.id]
            if callable(fn):
                return fn(*[_ev(a) for a in node.args])
        raise ValueError("unsupported")

    try:
        val = _ev(tree)
        if isinstance(val, bool) or not isinstance(val, (int, float)) or math.isnan(val) or math.isinf(val):
            return None
        if isinstance(val, float) and val.is_integer() and abs(val) < 1e15:
            return str(int(val))
        return f"{val:.10g}"
    except Exception:
        return None


def load_apps():
    dirs = [
        os.path.expanduser("~/.local/share/applications"),
        "/usr/share/applications",
        "/var/lib/flatpak/exports/share/applications",
    ]
    seen = set()
    apps = []
    for d in dirs:
        for p in sorted(glob.glob(os.path.join(d, "*.desktop"))):
            try:
                cp = configparser.ConfigParser(interpolation=None)
                cp.read(p, encoding="utf-8")
                if "Desktop Entry" not in cp:
                    continue
                de = cp["Desktop Entry"]
                if de.get("Type") != "Application":
                    continue
                if de.get("NoDisplay", "").lower() == "true" or de.get("Hidden", "").lower() == "true":
                    continue
                name = de.get("Name", "").strip()
                exec_cmd = de.get("Exec", "").strip()
                if not name or not exec_cmd:
                    continue
                key = name.lower()
                if key in seen:
                    continue
                seen.add(key)
                icon = de.get("Icon", "application-x-executable").strip()
                comment = de.get("Comment", "") or de.get("GenericName", "")
                clean_exec = " ".join(tok for tok in exec_cmd.split() if not tok.startswith("%"))
                aliases = " ".join([
                    os.path.basename(p).replace(".desktop", ""),
                    de.get("Keywords", ""),
                    de.get("GenericName", ""),
                ]).lower()
                if "visual studio code" in name.lower():
                    aliases += " vscode code"
                apps.append({
                    "kind": "cmd",
                    "title": name,
                    "subtitle": "Application",
                    "search_extra": aliases + " " + comment.lower(),
                    "icon": icon,
                    "iconFile": "",
                    "payload": clean_exec,
                    "terminal": de.get("Terminal", "").lower() == "true",
                    "appTag": "vscode" if "visual studio code" in name.lower() else (
                        "browser" if any(b in name.lower() for b in ("brave", "chromium", "firefox")) else (
                        "terminal" if "kitty" in name.lower() or "konsole" in name.lower() else "app"
                    )),
                })
            except Exception:
                continue
    apps.sort(key=lambda x: x["title"].lower())
    return apps


def load_system_items():
    return [
        {"kind": "cmd", "title": "Lock Screen", "subtitle": "System", "search_extra": "lock screen", "icon": "system-lock-screen", "iconFile": "", "payload": "loginctl lock-session", "terminal": False, "appTag": "system"},
        {"kind": "cmd", "title": "Sleep", "subtitle": "System", "search_extra": "suspend sleep", "icon": "system-suspend", "iconFile": "", "payload": "systemctl suspend", "terminal": False, "appTag": "system"},
        {"kind": "cmd", "title": "Restart", "subtitle": "System", "search_extra": "reboot restart", "icon": "system-reboot", "iconFile": "", "payload": "qdbus6 org.kde.LogoutPrompt /LogoutPrompt promptReboot", "terminal": False, "appTag": "system"},
        {"kind": "cmd", "title": "Power Off", "subtitle": "System", "search_extra": "shutdown power off", "icon": "system-shutdown", "iconFile": "", "payload": "qdbus6 org.kde.LogoutPrompt /LogoutPrompt promptShutDown", "terminal": False, "appTag": "system"},
        {"kind": "cmd", "title": "Log Out", "subtitle": "System", "search_extra": "logout sign out", "icon": "system-log-out", "iconFile": "", "payload": "qdbus6 org.kde.LogoutPrompt /LogoutPrompt promptAll", "terminal": False, "appTag": "system"},
        {"kind": "cmd", "title": "Toggle Night Light", "subtitle": "Display Action", "search_extra": "night light warm", "icon": "weather-clear-night", "iconFile": "", "payload": "qdbus6 org.kde.kglobalaccel /component/kwin invokeShortcut 'Toggle Night Color'", "terminal": False, "appTag": "system"},
        {"kind": "cmd", "title": "Toggle Do Not Disturb", "subtitle": "Notifications", "search_extra": "dnd mute notifications", "icon": "notifications-disabled", "iconFile": "", "payload": "qdbus6 org.kde.kglobalaccel /component/plasmashell invokeShortcut 'toggle do not disturb'", "terminal": False, "appTag": "system"},
        {"kind": "cmd", "title": "Clipboard History", "subtitle": "Open Klipper (Meta+V)", "search_extra": "clipboard copy paste history", "icon": "edit-paste", "iconFile": "", "payload": "qdbus6 org.kde.kglobalaccel /component/plasmashell invokeShortcut 'show-history'", "terminal": False, "appTag": "system"},
        {"kind": "cmd", "title": "Display Settings", "subtitle": "Resolution & Scaling", "search_extra": "screen monitor display scale", "icon": "preferences-desktop-display", "iconFile": "", "payload": "kcmshell6 kcm_kscreen", "terminal": False, "appTag": "system"},
        {"kind": "cmd", "title": "Wi-Fi & Network", "subtitle": "System Settings", "search_extra": "wifi network internet", "icon": "preferences-system-network", "iconFile": "", "payload": "kcmshell6 kcm_networkmanagement", "terminal": False, "appTag": "system"},
        {"kind": "cmd", "title": "Bluetooth Settings", "subtitle": "System Settings", "search_extra": "bluetooth bt pair", "icon": "preferences-system-bluetooth", "iconFile": "", "payload": "kcmshell6 kcm_bluetooth", "terminal": False, "appTag": "system"},
        {"kind": "cmd", "title": "Power & Energy", "subtitle": "Battery & Profiles", "search_extra": "battery power profile", "icon": "preferences-system-power-management", "iconFile": "", "payload": "kcmshell6 kcm_powerdevilprofilesconfig", "terminal": False, "appTag": "system"},
        {"kind": "cmd", "title": "Sound Settings", "subtitle": "Audio Outputs", "search_extra": "sound audio volume speaker", "icon": "preferences-desktop-sound", "iconFile": "", "payload": "kcmshell6 kcm_pulseaudio", "terminal": False, "appTag": "system"},
    ]


def search_files(query):
    ql = query.lower()
    home = os.path.expanduser("~")
    roots = [
        os.path.join(home, "Desktop"),
        os.path.join(home, "Projects"),
        os.path.join(home, "Documents"),
        os.path.join(home, "Downloads"),
    ]
    hits = []
    # Also surface VS Code settings.json nicely when searching code/vscode/settings
    if any(k in ql for k in ("vscode", "code", "settings")):
        cfg = os.path.join(home, ".config/Code/User/settings.json")
        if os.path.exists(cfg):
            hits.append({
                "kind": "open",
                "title": "settings.json",
                "subtitle": "~/.config/Code/User",
                "icon": "",
                "iconFile": icon_uri("file-json.svg"),
                "payload": cfg,
                "terminal": False,
                "appTag": "file",
            })

    for r in roots:
        if not os.path.isdir(r):
            continue
        try:
            for entry in os.scandir(r):
                if entry.name.startswith(".") or entry.name.lower().endswith(".desktop"):
                    continue
                if ql in entry.name.lower():
                    is_dir = entry.is_dir()
                    rel_dir = r.replace(home, "~")
                    is_json = entry.name.lower().endswith(".json")
                    hits.append({
                        "kind": "open",
                        "title": entry.name,
                        "subtitle": (f"Folder  ·  {rel_dir}" if is_dir else rel_dir),
                        "icon": "folder" if is_dir else ("" if is_json else "text-x-generic"),
                        "iconFile": icon_uri("file-json.svg") if (not is_dir and is_json) else "",
                        "payload": entry.path,
                        "terminal": False,
                        "appTag": "folder" if is_dir else "file",
                    })
                    if len(hits) >= 3:
                        return hits
        except Exception:
            continue
    return hits


_BOOST_APPS = {
    "visual studio code": 40,
    "kitty": 40,
    "brave": 40,
    "dolphin": 36,
    "obsidian": 36,
    "slack": 36,
    "chromium": 32,
    "system settings": 34,
    "discover": 28,
    "oracle virtualbox": 26,
    "virtualbox": 26,
    "youtube music": 32,
    "spotify": 30,
    "firefox": 28,
    "spectacle": 24,
    "ark": 18,
    "okular": 18,
    "konsole": 16,
    "vlc": 20,
}

_PENALIZE_PREFIXES = (
    "accessibility inspector", "akonadi", "avahi", "contact print",
    "contact theme", "kig", "kigo", "samegame", "telly skout", "tokodon",
    "kmag", "kmousetool", "kmouth", "ktimetracker", "ktnef", "pim ",
    "sieve", "qt ", "cmake", "designer", "linguist", "assistant",
)


def _priority_bonus(title_lower):
    for name, bonus in _BOOST_APPS.items():
        if title_lower == name or title_lower.startswith(name):
            return bonus
    for p in _PENALIZE_PREFIXES:
        if title_lower.startswith(p):
            return -25
    return 0


def build_actions(active_item):
    tag = active_item.get("appTag", "default") if active_item else "default"
    if tag == "vscode":
        return [
            {"title": "New Window", "iconFile": icon_uri("act-plus.svg"), "shortcut": "Ctrl N", "key": "n", "shift": False, "kind": "cmd", "payload": "code --new-window"},
            {"title": "New File", "iconFile": icon_uri("act-code.svg"), "shortcut": "Ctrl ⇧ N", "key": "n", "shift": True, "kind": "cmd", "payload": "code"},
            {"title": "Open Folder...", "iconFile": icon_uri("act-folder.svg"), "shortcut": "Ctrl O", "key": "o", "shift": False, "kind": "cmd", "payload": "dolphin"},
        ]
    if tag == "browser":
        exe = (active_item.get("payload", "brave").split() or ["brave"])[0]
        return [
            {"title": "New Window", "iconFile": icon_uri("act-plus.svg"), "shortcut": "Ctrl N", "key": "n", "shift": False, "kind": "cmd", "payload": f"{exe} --new-window"},
            {"title": "Private Window", "iconFile": icon_uri("act-lock.svg"), "shortcut": "Ctrl ⇧ N", "key": "n", "shift": True, "kind": "cmd", "payload": f"{exe} --incognito"},
            {"title": "Open Downloads...", "iconFile": icon_uri("act-folder.svg"), "shortcut": "Ctrl O", "key": "o", "shift": False, "kind": "open", "payload": os.path.expanduser("~/Downloads")},
        ]
    if tag in ("folder", "file"):
        path = active_item.get("payload", os.path.expanduser("~"))
        target_dir = path if tag == "folder" else os.path.dirname(path)
        return [
            {"title": "Open in VS Code", "iconFile": icon_uri("act-code.svg"), "shortcut": "Ctrl N", "key": "n", "shift": False, "kind": "cmd", "payload": f"code '{path}'"},
            {"title": "Open Terminal Here", "iconFile": icon_uri("act-term.svg"), "shortcut": "Ctrl ⇧ N", "key": "n", "shift": True, "kind": "cmd", "payload": f"kitty -d '{target_dir}'"},
            {"title": "Copy Path", "iconFile": icon_uri("act-copy.svg"), "shortcut": "Ctrl O", "key": "o", "shift": False, "kind": "copy", "payload": path},
        ]
    return [
        {"title": "New Terminal Window", "iconFile": icon_uri("act-term.svg"), "shortcut": "Ctrl N", "key": "n", "shift": False, "kind": "cmd", "payload": "kitty"},
        {"title": "Open Files", "iconFile": icon_uri("act-folder.svg"), "shortcut": "Ctrl O", "key": "o", "shift": False, "kind": "cmd", "payload": "dolphin"},
        {"title": "Lock Screen", "iconFile": icon_uri("act-lock.svg"), "shortcut": "Ctrl ⇧ L", "key": "l", "shift": True, "kind": "cmd", "payload": "loginctl lock-session"},
    ]


class SpotlightBridge(QObject):
    resultsChanged = pyqtSignal()
    actionsChanged = pyqtSignal()

    def __init__(self):
        super().__init__()
        self._apps = load_apps()
        self._system = load_system_items()
        self._defaults = self._build_defaults()
        self._results = list(self._defaults)
        self._actions = build_actions(self._results[0] if self._results else None)

    def _build_defaults(self):
        wanted = [
            ("visual studio code", "VS Code"),
            ("kitty", "Kitty"),
            ("brave", "Brave"),
            ("dolphin", "Dolphin"),
        ]
        out = []
        for match_key, _label in wanted:
            found = next((a for a in self._apps if a["title"].lower() == match_key), None)
            if not found:
                found = next((a for a in self._apps if match_key in a["title"].lower()), None)
            if found:
                out.append(found)
        return out

    @pyqtProperty("QVariantList", notify=resultsChanged)
    def results(self):
        return self._results

    @pyqtProperty("QVariantList", notify=actionsChanged)
    def actions(self):
        return self._actions

    @pyqtSlot(int)
    def syncActiveIndex(self, idx):
        item = self._results[idx] if 0 <= idx < len(self._results) else None
        new_actions = build_actions(item)
        if new_actions != self._actions:
            self._actions = new_actions
            self.actionsChanged.emit()

    @pyqtSlot(str)
    def updateQuery(self, query):
        q = (query or "").strip()
        if not q:
            self._results = list(self._defaults)
            self.resultsChanged.emit()
            self._actions = build_actions(self._results[0] if self._results else None)
            self.actionsChanged.emit()
            return

        out = []
        if q.startswith(">") or q.startswith("!"):
            in_term = q.startswith("!")
            cmd = q[1:].strip()
            if cmd:
                out.append({
                    "kind": "cmd",
                    "title": cmd,
                    "subtitle": "Run in Kitty" if in_term else "Shell command",
                    "icon": "utilities-terminal",
                    "iconFile": "",
                    "payload": cmd,
                    "terminal": in_term,
                    "appTag": "terminal",
                })
            self._results = out
            self.resultsChanged.emit()
            self._actions = build_actions(out[0] if out else None)
            self.actionsChanged.emit()
            return

        calc = safe_eval_math(q)
        if calc is not None:
            out.append({
                "kind": "copy",
                "title": calc,
                "subtitle": f"{q} = {calc}  ·  Enter to copy",
                "icon": "accessories-calculator",
                "iconFile": "",
                "payload": calc,
                "terminal": False,
                "appTag": "default",
            })

        ql = q.lower()
        scored = []
        for item in self._apps + self._system:
            t = item["title"].lower()
            extra = item.get("search_extra", "")
            if t == ql:
                score = 100
            elif t.startswith(ql):
                score = 88
            elif ql in extra.split():
                score = 86
            elif any(w.startswith(ql) for w in t.split()):
                score = 72
            elif ql in t:
                score = 56
            elif ql in extra:
                score = 28
            else:
                continue
            scored.append((score + _priority_bonus(t), item["subtitle"] != "Application", item))

        scored.sort(key=lambda x: (-x[0], x[1], x[2]["title"].lower()))
        out.extend([x[2] for x in scored[:2]])

        if len(q) >= 3:
            out.extend(search_files(q))

        if len(scored) > 2:
            for x in scored[2:4]:
                if x[2] not in out:
                    out.append(x[2])

        url = "https://www.google.com/search?q=" + urllib.parse.quote_plus(q)
        out.append({
            "kind": "open",
            "title": f"Search web for {q}",
            "subtitle": f"https://www.google.com/search?q={urllib.parse.quote_plus(q)}",
            "icon": "",
            "iconFile": icon_uri("act-globe.svg"),
            "payload": url,
            "terminal": False,
            "appTag": "default",
        })

        self._results = out[:5]
        self.resultsChanged.emit()
        self._actions = build_actions(self._results[0] if self._results else None)
        self.actionsChanged.emit()

    @pyqtSlot(int)
    def runResult(self, idx):
        if 0 <= idx < len(self._results):
            item = self._results[idx]
            sys.stderr.write(f"[spotlight] runResult[{idx}]: {item.get('title')} ({item.get('payload')})\n")
            sys.stderr.flush()
            self._execute(item)

    @pyqtSlot(int)
    def runAction(self, idx):
        if 0 <= idx < len(self._actions):
            item = self._actions[idx]
            sys.stderr.write(f"[spotlight] runAction[{idx}]: {item.get('title')} ({item.get('payload')})\n")
            sys.stderr.flush()
            self._execute(item)

    @pyqtSlot(str, bool, result=bool)
    def triggerShortcut(self, key_char, shift_held):
        k = (key_char or "").lower()
        for a in self._actions:
            if a.get("key") == k and bool(a.get("shift")) == bool(shift_held):
                sys.stderr.write(f"[spotlight] shortcut Ctrl+{k}: {a.get('title')}\n")
                sys.stderr.flush()
                self._execute(a)
                return True
        return False

    def _execute(self, item):
        kind = item.get("kind", "cmd")
        payload = item.get("payload", "")
        if not payload:
            return
        if kind == "copy":
            cb = QGuiApplication.clipboard()
            if cb:
                cb.setText(str(payload))
            return
        if kind == "open":
            subprocess.Popen(["xdg-open", str(payload)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
            return
        if item.get("terminal"):
            subprocess.Popen(["kitty", "-e", "bash", "-lc", f"{payload}; exec bash"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        else:
            subprocess.Popen(["bash", "-lc", f"nohup {payload} >/dev/null 2>&1 &"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)


class SpotlightController(QObject):
    def __init__(self, win):
        super().__init__()
        self._win = win

    @pyqtSlot()
    def toggle(self):
        QMetaObject.invokeMethod(self._win, "toggleSpotlight", Qt.ConnectionType.QueuedConnection)

    @pyqtSlot()
    def show(self):
        QMetaObject.invokeMethod(self._win, "openSpotlight", Qt.ConnectionType.QueuedConnection, Q_ARG("QVariant", ""))

    @pyqtSlot(str)
    def showQuery(self, query):
        QMetaObject.invokeMethod(self._win, "openSpotlight", Qt.ConnectionType.QueuedConnection, Q_ARG("QVariant", query))

    @pyqtSlot()
    def hide(self):
        QMetaObject.invokeMethod(self._win, "closeSpotlight", Qt.ConnectionType.QueuedConnection)


@pyqtClassInfo("D-Bus Interface", "org.kde.krunner.App")
class KRunnerAppAdaptor(QDBusAbstractAdaptor):

    def __init__(self, parent, win):
        super().__init__(parent)
        self._win = win

    @pyqtSlot()
    def display(self):
        QMetaObject.invokeMethod(self._win, "openSpotlight", Qt.ConnectionType.QueuedConnection, Q_ARG("QVariant", ""))

    @pyqtSlot(str)
    def displaySingleRunner(self, _runner):
        QMetaObject.invokeMethod(self._win, "openSpotlight", Qt.ConnectionType.QueuedConnection, Q_ARG("QVariant", ""))

    @pyqtSlot()
    def displayWithClipboardContents(self):
        cb = QGuiApplication.clipboard()
        txt = cb.text() if cb else ""
        QMetaObject.invokeMethod(self._win, "openSpotlight", Qt.ConnectionType.QueuedConnection, Q_ARG("QVariant", txt))

    @pyqtSlot(str)
    def query(self, term):
        QMetaObject.invokeMethod(self._win, "openSpotlight", Qt.ConnectionType.QueuedConnection, Q_ARG("QVariant", term))

    @pyqtSlot(str, str)
    def querySingleRunner(self, _runner, term):
        QMetaObject.invokeMethod(self._win, "openSpotlight", Qt.ConnectionType.QueuedConnection, Q_ARG("QVariant", term))

    @pyqtSlot()
    def toggleDisplay(self):
        QMetaObject.invokeMethod(self._win, "toggleSpotlight", Qt.ConnectionType.QueuedConnection)


@pyqtClassInfo("D-Bus Interface", "org.freedesktop.Application")
class FreedesktopAppAdaptor(QDBusAbstractAdaptor):
    def __init__(self, parent, win):
        super().__init__(parent)
        self._win = win

    @pyqtSlot("QVariantMap")
    def Activate(self, _platform_data):
        QMetaObject.invokeMethod(self._win, "openSpotlight", Qt.ConnectionType.QueuedConnection, Q_ARG("QVariant", ""))

    @pyqtSlot("QStringList", "QVariantMap")
    def Open(self, uris, _platform_data):
        term = uris[0] if uris else ""
        QMetaObject.invokeMethod(self._win, "openSpotlight", Qt.ConnectionType.QueuedConnection, Q_ARG("QVariant", term))

    @pyqtSlot(str, "QVariantList", "QVariantMap")
    def ActivateAction(self, action_name, parameter, _platform_data):
        term = ""
        if parameter and len(parameter) > 0:
            term = str(parameter[0])
        sys.stderr.write(f"[spotlight] ActivateAction({action_name!r}, {term!r})\n")
        sys.stderr.flush()
        if action_name.lower() == "query":
            QMetaObject.invokeMethod(self._win, "openSpotlight", Qt.ConnectionType.QueuedConnection, Q_ARG("QVariant", term))
        else:
            QMetaObject.invokeMethod(self._win, "openSpotlight", Qt.ConnectionType.QueuedConnection, Q_ARG("QVariant", ""))


def main():
    signal.signal(signal.SIGCHLD, signal.SIG_IGN)
    app = QApplication(sys.argv)
    app.setApplicationName("Nexus Spotlight")
    app.setDesktopFileName("nexus-spotlight")
    app.setQuitOnLastWindowClosed(False)

    bus = QDBusConnection.sessionBus()
    if not bus.registerService(SERVICE):
        sys.exit(0)
    bus.registerService("org.kde.krunner")

    bridge = SpotlightBridge()
    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("spotlight", bridge)
    qml_path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "spotlight.qml")
    engine.load(QUrl.fromLocalFile(qml_path))
    if not engine.rootObjects():
        sys.stderr.write("Failed to load spotlight.qml\n")
        sys.exit(1)

    win = engine.rootObjects()[0]
    ctrl = SpotlightController(win)
    bus.registerObject(PATH, ctrl, QDBusConnection.RegisterOption.ExportAllSlots)

    krunner_host = QObject()
    krunner_adaptor = KRunnerAppAdaptor(krunner_host, win)
    bus.registerObject("/App", krunner_host, QDBusConnection.RegisterOption.ExportAdaptors)

    fdo_host = QObject()
    fdo_adaptor = FreedesktopAppAdaptor(fdo_host, win)
    bus.registerObject("/org/kde/krunner", fdo_host, QDBusConnection.RegisterOption.ExportAdaptors)

    def ensure_alt_space():
        # Guard against KDE Plasma 6.8 boot race leaving Alt+Space (0x8000020) unbound
        try:
            out = subprocess.check_output(
                ["gdbus", "call", "--session", "--dest", "org.kde.kglobalaccel",
                 "--object-path", "/kglobalaccel", "--method", "org.kde.KGlobalAccel.action", "134217760"],
                text=True, stderr=subprocess.DEVNULL, timeout=2.0,
            ).strip()
            if "@as []" in out:
                subprocess.run(
                    ["gdbus", "call", "--session", "--dest", "org.kde.kglobalaccel",
                     "--object-path", "/kglobalaccel", "--method", "org.kde.KGlobalAccel.setForeignShortcut",
                     "['nexus-spotlight.desktop', '_launch', 'Twilight Spotlight', 'Twilight Spotlight']", "[134217760]"],
                    stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=2.0,
                )
        except Exception:
            pass

    from PyQt6.QtCore import QTimer
    QTimer.singleShot(1500, ensure_alt_space)
    sys.exit(app.exec())


if __name__ == "__main__":
    main()
