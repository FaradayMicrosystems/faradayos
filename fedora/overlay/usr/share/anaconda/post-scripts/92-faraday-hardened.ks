# FaradayOS Standard or Hardened, as picked on the installer's first page (/usr/bin/faraday-install).
# Outside the new system first, to read the choice from the live system.
%post --nochroot
R="${ANA_INSTALL_PATH:-/mnt/sysroot}"
C=$(cat /run/faraday/install-profile 2>/dev/null)
mkdir -p "$R/etc/faraday"
echo standard > "$R/etc/faraday/profile"
if [ "$C" = hardened ]; then touch "$R/etc/faraday/harden-pending"; fi
%end
%post
if [ -e /etc/faraday/harden-pending ]; then
  /usr/bin/faraday-harden on --install > /var/log/faraday-harden.log 2>&1 || true   # not finished: retried at first start
fi
restorecon -RF /etc/faraday /var/log/faraday-harden.log 2>/dev/null || true
%end
