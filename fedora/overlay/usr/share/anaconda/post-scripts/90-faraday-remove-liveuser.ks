# FaradayOS: the installed system starts at the login screen, not the live session
%post
/usr/share/faraday/remove-liveuser.sh --installed
systemctl set-default graphical.target     # however it was installed (a text install chose no login screen)
%end
