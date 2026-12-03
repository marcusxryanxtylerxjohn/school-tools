# School Tools

Made for **HSHS students** using Linux on their laptops: little helpers for school, in one plain window,
for people who'd rather not use the terminal.

## Download

| Your laptop | Get | Then |
|---|---|---|
| Ubuntu, Mint, Debian, Pop!_OS | [school-tools.deb](https://github.com/marcusxryanxtylerxjohn/school-tools/releases/latest/download/school-tools.deb) | Double-click, Install |
| Fedora, openSUSE | [school-tools.rpm](https://github.com/marcusxryanxtylerxjohn/school-tools/releases/latest/download/school-tools.rpm) | Double-click, Install |
| Any distro (Intel/AMD) | [school-tools-x86_64.AppImage](https://github.com/marcusxryanxtylerxjohn/school-tools/releases/latest/download/school-tools-x86_64.AppImage) | Allow executing, double-click |
| Any distro (ARM) | [school-tools-aarch64.AppImage](https://github.com/marcusxryanxtylerxjohn/school-tools/releases/latest/download/school-tools-aarch64.AppImage) | Allow executing, double-click |
| Anything else | [school-tools.zip](https://github.com/marcusxryanxtylerxjohn/school-tools/releases/latest/download/school-tools.zip) | Extract, see [README.txt](README.txt) |

Details for each are under "Getting it" in [README.txt](README.txt). Once you have it, "Update School Tools" in the app keeps it up to date.

| Tool | What it does |
|---|---|
| School Wi-Fi | Connects to WIRELESS-5 / WIRELESS-2.4 with your school login, certificate included |
| School apps | Outlook, Teams, OneNote, OneDrive, Word, PowerPoint, Excel, Connect and Compass in your app menu |
| OneDrive | Keeps your school OneDrive in a folder on your laptop (uses [OneDrive Client for Linux](https://github.com/abraunegg/onedrive)), browser sign-in |
| Minecraft Education | Installs [EduLauncher](https://github.com/marcusxryanxtylerxjohn/EduLauncher) (Intel/AMD or ARM) with the school fixes |
| Document fonts | Free fonts with the same sizes as Calibri, Cambria, Georgia, Arial, Times New Roman |
| Internet check | Says in plain words why the internet or school Wi-Fi isn't working, and spots Wi-Fi programs fighting each other (common on Arch). Changes nothing |
| Fix website warnings | Adds the school web filter's certificate to your browsers (and can remove it) |
| Battery health | How worn out your battery is |
| Update School Tools | Gets the newest version of School Tools from here, keeping everything you set up |
| System info | The details someone needs to help you, without personal info |

Runs as your normal user, no admin password. Needs Python 3 and GTK 3 (if they're missing it tells you the
command for your distro). Tested on Gentoo, Fedora and EndeavourOS. Works on GNOME, KDE, XFCE, Cinnamon,
MATE, and tiling window managers like Hyprland, Sway and i3 (README.txt has keybinds and window rules).
Also runs on **FreeBSD and OpenBSD** (new: School apps, website warnings, fonts, battery, system info and updates so far; see README.txt).

Each tool is a folder in `tools/` with a `tool.json` and a `run.sh`. README.txt explains how to add one.
The fonts in `tools/fonts/files/` are under their own licences (SIL Open Font License), included next to them.
