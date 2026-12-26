# Release test

Every release passes two tests, in this order.

1. **Virtual machine, automatic.** Each ISO build starts the ISO like a USB stick: firmware, boot menu, no key pressed
   (`fedora/test/vm/scenario_realboot.py`). No FARADAY logo fails the build, so it is not released.
   On the performance edition the desktop must appear too. Workplace is not checked for that here: the test machine has
   no 3D graphics, and without 3D workplace stops at a text screen (it has no KDE to fall back to).
   The pictures are in the build's `real-boot-*` files.
2. **Real computer, by hand.** Write the ISO to a USB stick, start the computer from it, press nothing.
   Watch for the logo and the tagline. Then open a terminal and run `faraday-hardware-test`.
   Send the report (`~/faraday-hardware-test.txt`). If the logo is missing, add a phone photo of what was there instead.

On a version older than the test itself, `curl` the script from `fedora/overlay/usr/bin/faraday-hardware-test`.

`faraday-hardware-test` only reads the system. It needs no sudo, touches no other drive, and leaves names, serial
numbers and disk IDs out of the report. Claude Code on the test computer runs it as
`faraday-hardware-test --logo yes` (or `no`), after asking what was on the screen.
On a live USB the report disappears at shutdown, so copy it first.
