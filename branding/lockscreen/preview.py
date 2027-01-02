#!/usr/bin/python3
"""Runs the FaradayOS Dusk skin off screen with a stand-in for SDDM / Ryoku's lock, and saves pictures.
   pip install PySide6-Essentials
   QT_QUICK_BACKEND=software python3 preview.py SKIN_DIR OUT_DIR WIDTH HEIGHT greeter|lock [shots|gif N]
shots: idle, typing, wrong password, right password (pictures idle.png typing.png failed.png unlocked.png).
gif:   sends 3 groups of flying foxes at once and saves N frames 250 ms apart (f0000.png ...).
The stand-in accepts the password "right" and refuses anything else."""
import sys, os, time
os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
from PySide6.QtCore import QObject, Signal, Slot, Property, QUrl, QTimer, Qt, QPoint
from PySide6.QtGui import QGuiApplication, QStandardItemModel, QStandardItem, QKeyEvent, QMouseEvent
from PySide6.QtCore import QEvent
from PySide6.QtQuick import QQuickView

SKIN, OUT, W, H, MODE = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4]), sys.argv[5]
PLAN = sys.argv[6] if len(sys.argv) > 6 else "shots"

class Sddm(QObject):
    loginFailed = Signal(); loginSucceeded = Signal(); informationMessage = Signal(str); surfaceRevealed = Signal()
    def __init__(self, lock): super().__init__(); self._lock = lock; self.calls = []
    @Slot(str, str, int)
    def login(self, u, p, s):
        self.calls.append(("login", u, p, s)); print("LOGIN", u, p, s, flush=True)
        QTimer.singleShot(400, self.loginSucceeded.emit if p == "right" else self.loginFailed.emit)
    @Slot()
    def reboot(self): print("REBOOT", flush=True)
    @Slot()
    def powerOff(self): print("POWEROFF", flush=True)
    @Slot()
    def suspend(self): print("SUSPEND", flush=True)
    def _fp(self): return True if self._lock else None
    fingerprintHint = Property(bool, lambda self: self._lock, constant=True)
    fingerprintReady = Property(bool, lambda self: False, constant=True)
    canSuspend = Property(bool, lambda self: True, constant=True)

app = QGuiApplication(sys.argv)
view = QQuickView()
ctx = view.rootContext()
sddm = Sddm(MODE == "lock")
ctx.setContextProperty("sddm", sddm)
ctx.setContextProperty("config", {"clock24h": "true"})
um = QStandardItemModel()
um.setItemRoleNames({Qt.UserRole + 1: b"name", Qt.UserRole + 2: b"realName"})
for n, r in [("aurora", "Aurora"), ("guest", "Guest")]:
    it = QStandardItem(); it.setData(n, Qt.UserRole + 1); it.setData(r, Qt.UserRole + 2); um.appendRow(it)
sm = QStandardItemModel(); sm.setItemRoleNames({Qt.UserRole + 1: b"name"})
for n in ["FaradayOS", "KDE Plasma"]:
    it = QStandardItem(); it.setData(n, Qt.UserRole + 1); sm.appendRow(it)
ctx.setContextProperty("userModel", um); ctx.setContextProperty("sessionModel", sm)
view.setResizeMode(QQuickView.SizeRootObjectToView)
view.resize(W, H)
view.setSource(QUrl.fromLocalFile(SKIN + "/Main.qml"))
if view.status() == QQuickView.Error:
    for e in view.errors(): print("QMLERR", e.toString())
    sys.exit(2)
view.show()
root = view.rootObject()
root.setProperty("width", W); root.setProperty("height", H)

def shot(name):
    img = view.grabWindow(); img.save(os.path.join(OUT, name)); print("SHOT", name, flush=True)
def key(text, k=0):
    for t in (QEvent.KeyPress, QEvent.KeyRelease):
        QGuiApplication.sendEvent(view, QKeyEvent(t, k, Qt.NoModifier, text))
def typ(s):
    for ch in s: key(ch, ord(ch.upper()))
steps = []
if PLAN == "shots":
    steps = [(300, lambda: sddm.surfaceRevealed.emit() if MODE == "lock" else None),
             (2600, lambda: shot("idle.png")),
             (100, lambda: typ("wrong")), (700, lambda: shot("typing.png")),
             (100, lambda: key("\r", Qt.Key_Return)), (1500, lambda: shot("failed.png")),
             (100, lambda: typ("right")), (100, lambda: key("\r", Qt.Key_Return)), (1200, lambda: shot("unlocked.png")),
             (100, app.quit)]
elif PLAN == "gif":
    steps = [(300, lambda: sddm.surfaceRevealed.emit() if MODE == "lock" else None)]
    from PySide6.QtCore import QMetaObject
    steps.append((1500, lambda: [QMetaObject.invokeMethod(root, "launchGroup") for _ in range(3)]))
    for i in range(int(sys.argv[7]) if len(sys.argv) > 7 else 60):
        steps.append((250, (lambda i=i: shot("f%04d.png" % i))))
    steps.append((100, app.quit))
t = 0
for d, f in steps:
    t += d; QTimer.singleShot(t, f)
app.exec()
print("CALLS", sddm.calls)
