# FaradayOS Touch: start the desktop (niri) when the faraday user is signed in on the first screen (tty1).
# Not exec'd: if the desktop stops, you land at a text prompt instead of a restart loop.
if [ "$(tty 2>/dev/null)" = /dev/tty1 ] && [ -z "${WAYLAND_DISPLAY:-}" ] && [ "$(id -un)" = faraday ] \
   && command -v niri-session >/dev/null 2>&1; then
  niri-session -l
  echo "The desktop stopped. Type  niri-session -l  to start it again."
fi
