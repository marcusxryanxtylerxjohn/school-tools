SCHOOL TOOLS
============

Made for HSHS students using Linux. Little helpers for school, in one window. No terminal needed.

Download: https://github.com/marcusxryanxtylerxjohn/school-tools/releases/latest
(see "GETTING IT" below for which file). Already have it? Use "Update School Tools" in the app.

Right now it has:
  - School Wi-Fi           connects your laptop to WIRELESS-5 / WIRELESS-2.4 with your school login
  - School apps            puts Outlook, Teams, OneNote, OneDrive, Word/PowerPoint/Excel, Connect and
                           Compass in your app menu, each opening like a normal app
  - OneDrive               keeps your school OneDrive in a folder on your laptop, like on Windows
  - Minecraft Education    installs Minecraft Education for Linux (Intel/AMD or ARM laptops)
  - Document fonts         makes teachers' Word files keep their layout in LibreOffice
                           (free look-alikes of Calibri, Cambria, Georgia, Arial, Times New Roman)
  - Internet check        internet not working or slow? tells you why, in plain words (changes nothing)
  - Fix website warnings   stops security warnings on school Wi-Fi by adding the school's
                           certificate to your browsers (and can remove it again)
  - Battery health         how worn out your battery is (changes nothing)
  - System info            the details someone needs to help you, with a Copy button
                           (leaves out your name, the laptop's name, serials, network names)
  - Update School Tools    gets the newest version of School Tools


GETTING IT
----------
From the download page above, pick ONE:

  Ubuntu, Linux Mint, Debian, Pop!_OS, Zorin   ->  school-tools.deb
  Fedora, openSUSE                             ->  school-tools.rpm
      Double-click it, click Install (it asks for your password once). It's then in your app menu
      as "School Tools", and it installs the GTK parts it needs by itself.
      (Terminal way: sudo apt install ./school-tools.deb   or   sudo dnf install ./school-tools.rpm)

  Any distro, one file, no password           ->  school-tools-x86_64.AppImage
                                                   (school-tools-aarch64.AppImage on ARM laptops)
      Right-click it > Properties > Permissions > tick "Allow executing file as program" (or in a
      terminal: chmod +x school-tools-*.AppImage), then double-click it. Click "Add to applications
      menu" so it's in your app menu. Keep it somewhere you won't delete (not Downloads).
      It uses your laptop's own Python and GTK, which most desktops have. If it won't start at all,
      run it from a terminal with  --appimage-extract-and-run  after its name.

  Anything else (Arch, Gentoo, NixOS...)      ->  school-tools.zip  (see HOW TO OPEN IT below)


HOW TO OPEN IT (the zip)
------------------------
1. Put school-tools.zip in your Home folder (somewhere you'll keep it, not Downloads).
2. Right-click it and pick "Extract Here" / "Extract archive here" / "Extract".
   You get a folder called school-tools.
3. Open it the way your desktop likes (below).
4. Click "Add to applications menu" at the bottom. After that it's in your app menu like any
   other app, and you never need the steps above again.

Which desktop do I have? If you don't know, it's usually: Ubuntu, Fedora, Pop!_OS = GNOME;
Kubuntu, KDE neon, EndeavourOS, Fedora KDE, openSUSE = KDE; Linux Mint = Cinnamon;
Xubuntu = XFCE.

  KDE Plasma           Double-click "School Tools". If it asks whether to run it, say yes
                       ("Execute" / "Continue").
  XFCE, Cinnamon,      Double-click "School Tools". If it says "Untrusted application launcher",
  MATE                 pick "Launch Anyway" (or "Mark Executable" / "Trust and Launch").
  GNOME                Double-clicking doesn't work (GNOME doesn't run launchers from folders).
                       Open the Terminal app once and type:
                           python3 ~/school-tools/school-tools.py
                       (On Ubuntu you can also right-click inside the folder, pick
                       "Open in Terminal" and type:  python3 school-tools.py)
  Hyprland, Sway, i3   See "TILING WINDOW MANAGERS" below.
  Anything else        Same as GNOME: open a terminal and type the command above.
  (COSMIC, ...)

No "Extract" when you right-click the zip? Open a terminal in your Home folder and type:
    unzip school-tools.zip
(or, if unzip isn't installed:  python3 -m zipfile -e school-tools.zip .  )


TILING WINDOW MANAGERS (Hyprland, Sway, i3)
-------------------------------------------
School Tools works on all three (GTK 3 runs natively on Wayland and on X11). There's nothing to
double-click, so start it from a terminal the first time:
    python3 ~/school-tools/school-tools.py
Click "Add to applications menu" and it shows up in launchers that read app entries: rofi -show drun,
wofi, fuzzel, walker, tofi-drun. (Plain dmenu / dmenu_run doesn't read them; use a keybind instead.)

Optional keybind and floating window, in your config file (Super+T, which is free in the default
configs of all three):

  Hyprland  (~/.config/hypr/hyprland.conf)
      bind = $mainMod, T, exec, python3 ~/school-tools/school-tools.py
      windowrule = float, class:^(school-tools)$
      (older Hyprland versions: windowrulev2 instead of windowrule)

  Sway  (~/.config/sway/config)
      bindsym $mod+t exec python3 ~/school-tools/school-tools.py
      for_window [app_id="school-tools"] floating enable

  i3  (~/.config/i3/config)
      bindsym $mod+t exec --no-startup-id python3 ~/school-tools/school-tools.py
      for_window [class="(?i)school-tools"] floating enable

Then reload the config (Hyprland does it by itself; Sway and i3: Super+Shift+C).

Things that trip up minimal setups:
- School Wi-Fi needs NetworkManager. If your Wi-Fi only runs on iwd (iwctl) or wpa_supplicant by
  hand, School Wi-Fi shows the one command that switches you over (see SCHOOL WI-FI below).
- Blank icons in the sidebar = no icon theme installed. Install adwaita-icon-theme or
  papirus-icon-theme.
- Plain/light look: that's the GTK theme. Set it (and dark mode) with nwg-look on Hyprland/Sway,
  or lxappearance on i3.


IF IT SAYS GTK IS MISSING
-------------------------
School Tools needs GTK for Python. Most desktops have it already. If not, the message tells you
the command for your distro. Here they all are. Type it in a terminal, enter your password,
then open School Tools again:

  Ubuntu / Kubuntu / Mint / Debian / Pop!_OS / Zorin:
                         sudo apt install python3-gi gir1.2-gtk-3.0
  Fedora:                sudo dnf install python3-gobject gtk3
  Arch / EndeavourOS / Manjaro / CachyOS:
                         sudo pacman -S --needed python-gobject gtk3
  openSUSE:              sudo zypper install python3-gobject-Gdk typelib-1_0-Gtk-3_0
  Gentoo:                sudo emerge --ask dev-python/pygobject x11-libs/gtk+:3
                         (use doas instead of sudo if that's what you have)
  Void:                  sudo xbps-install python3-gobject gtk+3
  Chimera Linux:         doas apk add python-gobject gtk+3
  Slackware:             a full install already has it; otherwise: slackpkg install pygobject3 gtk+3
  Alpine / postmarketOS: doas apk add py3-gobject3 gtk+3.0
  NixOS:                 no install needed, run it like this from the school-tools folder:
                         nix-shell -p gtk3 gobject-introspection 'python3.withPackages (p: [ p.pygobject3 ])' --run 'python3 school-tools.py'
                         (not tested yet)


FREEBSD AND OPENBSD
-------------------
School Tools also runs on FreeBSD and OpenBSD, showing only the tools that work there. So far that's
School apps, Fix website warnings, Document fonts, Battery health, System info and Update School Tools
(more are coming). System info also tells you if FreeBSD/OpenBSD has no driver for your Wi-Fi card.
This is new and less tested: tell whoever gave you this how it goes.
1. Install what it needs, as root (with su, sudo or doas):
     FreeBSD:  pkg install lang/python3 devel/py-gobject3 x11-toolkits/gtk30 bash curl nss
     OpenBSD:  pkg_add py3-gobject3 gtk+3 bash curl nss
2. Use the zip (see HOW TO OPEN IT), and start it from a terminal the first time:
     python3 ~/school-tools/school-tools.py
3. Click "Add to applications menu".


TRYING IT ON A LIVE USB
-----------------------
A live USB (booting Linux off a USB stick without installing it) forgets everything when you
shut down: apps you installed, School Tools' changes, saved Wi-Fi, downloads. Good for testing,
but you set everything up again each time you boot it.
- sudo doesn't ask for a password on most live USBs.
- On an Arch-based live USB (EndeavourOS, Manjaro...) use  sudo pacman -Sy python-gobject gtk3
  (with -Sy) if GTK is missing, because the live USB's package list is out of date.
- The Minecraft installer probably won't fit: a live USB keeps everything in RAM.
- Don't click "Install" on the live USB's desktop unless you want to replace what's on the laptop.


SCHOOL WI-FI
------------
Type your school username (like firstname.lastname) and password, click "Set up Wi-Fi".
- Your password is only saved on your own laptop.
- If it doesn't connect but your password is right, it may have EXPIRED. It can still work on
  Outlook/Teams but not on Wi-Fi. Log into a school computer to change it, then try again.
- Don't keep retrying with a wrong password, the school can lock your account for a while.
- If it fails, the message says why (wrong password, weak signal, certificate...), worked out from
  the laptop's Wi-Fi log.

Arch (and some other distros) often have TWO Wi-Fi programs running at once: iwd, left on by the
installer, plus NetworkManager. They fight over the Wi-Fi card, so it drops out or won't log in.
School Wi-Fi and Internet check both spot this and show the command that turns the extra one off
(like  sudo systemctl disable --now iwd.service). Same if NetworkManager is set to run Wi-Fi
through iwd, which can't do school Wi-Fi: they show the command that switches it back.

Connected but websites crawl or only load after lots of refreshes? Run "Internet check" WHILE
it's happening (on the school Wi-Fi). It times the Wi-Fi link, the DNS servers, a few websites,
IPv6 and the download speed, and says which one is the problem (with the fix if there is one).

Still not working? Run "Internet check", click Copy under Details and send it to whoever's
helping you. At the bottom it has the technical bits (Wi-Fi card, what's running, the timings,
the Wi-Fi log from the last times you were at school), with your username and password left out.


SCHOOL APPS
-----------
Tick the ones you want, type your school's Compass address (like yourschool.compass.education),
click Apply. They show up in your app menu under Office and Education. If Chrome, Chromium,
Brave, Edge or Vivaldi is installed, each opens in its own app window; with only Firefox they
open in a new Firefox window. Sign in once with your school account and it remembers you.


ONEDRIVE
--------
Keeps your school OneDrive in a folder on your laptop, like the OneDrive app on Windows: change or
add a file in that folder and it uploads, new files from OneDrive download by themselves. It uses
the free "OneDrive Client for Linux" (https://github.com/abraunegg/onedrive).
1. Choose where the OneDrive folder goes (it makes a folder called OneDrive inside the one you pick;
   your home folder is fine) and click Apply.
2. The first time, it builds the app, which takes a few minutes. Do this at HOME or on a hotspot:
   school Wi-Fi blocks the download.
3. Your browser opens: sign in with your school Microsoft account (the one for Outlook/Teams).
4. That's it. Everything downloads into the folder (the first time can take a while), it keeps
   syncing in the background and starts by itself when you log in. The folder is in your file
   manager's sidebar as "OneDrive".
Good to know:
- Deleting a file in the folder deletes it from OneDrive too, just like on Windows.
- It checks for changes every few minutes, and stops downloading before your disk gets full.
- Stopped syncing (e.g. after changing your school password)? Choose "Sign in again".
- "Update the OneDrive client" builds a newer client when School Tools comes with one (after
  "Update School Tools"). Setting it up again also tells you when there's a newer one.
- If it says build tools are missing, it shows the one command to install them, then click Apply again.
- "Remove it" stops syncing and signs out, but never deletes your files.
- If OneDrive was already set up on your laptop some other way, it leaves that alone.
- On i3, Sway or Hyprland it can't start itself at login: it shows the line to add to your config.


DOCUMENT FONTS
--------------
Installs Carlito (= Calibri), Caladea (= Cambria), Gelasio (= Georgia) and, if your laptop doesn't
have them, Liberation Sans/Serif/Mono (= Arial, Times New Roman, Courier New). They have exactly the
same letter sizes as the Microsoft fonts, so documents don't reflow. Restart LibreOffice afterwards.
All are free fonts (SIL Open Font License); the licences are in tools/fonts/files/.
Newer Word files may use Aptos, which has no free look-alike yet.


MINECRAFT EDUCATION
-------------------
Installs EduLauncher, which runs the Android version of Minecraft Education on Linux, with the
school sign-in and multiplayer fixes already in it. It needs Flatpak (it tells you how to get it
on your distro, NixOS included) and about 3.5 GB free. No admin password needed.
- Install it at HOME or on a phone hotspot, not on school Wi-Fi: the school's web filter blocks the
  downloads (it tells you if that's the problem). Once installed, the game works on school Wi-Fi.
- "Laptop type": leave it on "Detect automatically" unless you know what you're doing.
- It only downloads the launcher (about 100 MB, plus about 1 GB of shared parts the first time).
  The game itself downloads from Google Play the first time you open it, and you sign in with
  your school account, so you need a Minecraft Education licence through your school.
- Sharing on a USB stick: put edulauncher-x86_64.flatpak (or edulauncher-aarch64.flatpak for ARM)
  in your Downloads folder and it uses that instead of downloading.
- The launcher comes from: https://github.com/marcusxryanxtylerxjohn/EduLauncher (releases)
- If it won't close:  flatpak kill io.github.sircreativezhlm.EduLauncher
- The ARM version is new and less tested.


FIX WEBSITE WARNINGS
--------------------
On school Wi-Fi the school's web filter checks secure (HTTPS) websites by re-signing them with
its own certificate. Browsers that don't know that certificate show security warnings.
This tool adds it to Firefox and Chrome-type browsers (normal, Snap or Flatpak), then you restart
the browser. Doing this lets the school read your secure browsing WHILE you're on school Wi-Fi
(it can't see anything on other networks). Pick "Remove the school certificate" to undo it.
If it says certutil is missing, it shows the one command to install it.
If Minecraft Education (EduLauncher) is installed, it also fixes its multiplayer on school Wi-Fi.


UPDATING
--------
Open School Tools, pick "Update School Tools" and click "Check for updates". If there's a newer
version it downloads it and swaps it in, then close School Tools and open it again.
- Everything the tools set up (Wi-Fi, OneDrive, fonts, Minecraft...) stays as it is, and so do
  tools you added yourself in tools/.
- Do it at home or on a hotspot: school Wi-Fi blocks the download.
- Minecraft Education: run its installer again ("Install or update") for the newest launcher.
- OneDrive: "Update the OneDrive client" in the OneDrive tool.
- By hand: download the new school-tools.zip, delete the old school-tools folder and extract the new
  one in the same place.


ADDING A NEW TOOL (for whoever makes them)
-----------------------------------------
Make a folder in tools/ with two files:

  tools/<name>/tool.json
    {
      "name": "Shown in the list",
      "description": "One or two sentences shown above the form.",
      "icon": "an icon name from the icon theme, e.g. network-wireless",
      "script": "run.sh",
      "button": "Text on the button",
      "order": 20,
      "inputs": [
        {"id": "username", "label": "Username", "type": "text", "placeholder": "...", "required": true, "strip_spaces": true},
        {"id": "password", "label": "Password", "type": "password", "required": true}
      ]
    }
    "inputs" can be empty ([]) for tools that just need a button.
    Input types:
      "text", "password"   a text box (password is hidden, with a "Show password" box)
      "check"              a tick box, value "1" or "0" ("required": true = must be ticked)
      "choice"             a drop-down: "options": [{"value": "a", "label": "Option A"}, ...]
      "folder"             a folder picker ("default": "~" starts in the home folder), value = the path
    "show_details": true opens the Details box after a successful run (for report-style tools).

  tools/<name>/run.sh   (or run.py)
    - Each input arrives as an environment variable: TOOL_USERNAME, TOOL_PASSWORD, ...
    - TOOL_GUI=1 is set when it runs from the app.
    - Print "@status Some message" to change the status line; everything else goes to Details.
    - Exit 0 = success (green), anything else = failed (shows Details).
    - It runs as the normal user, not root.

The app finds new tool folders by itself the next time it opens.
