#!/usr/bin/env python3
"""School Tools: a small window that runs the helper scripts in the tools/ folder.

Each tool is a folder inside tools/ with:
  tool.json  name, description, icon, button text and the form fields
  run.sh     the script; it gets each form field as a TOOL_<FIELD> environment variable
See README.txt for how to add a tool.
"""
import json
import os
import shutil
import signal
import subprocess
import sys
import threading
from pathlib import Path

APP_DIR = Path(__file__).resolve().parent
TOOLS_DIR = APP_DIR / "tools"
DATA_HOME = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
MENU_FILE = DATA_HOME / "applications" / "school-tools.desktop"
ICON_FILE = APP_DIR / "school-tools.svg"


def read_text(path, default=""):
    try:
        return path.read_text(encoding="utf-8").strip()
    except OSError:
        return default


VERSION = read_text(APP_DIR / "VERSION", "?")
# How this copy was installed: "deb" or "rpm" (system package), "appimage", or "" (the zip)
PACKAGED = read_text(APP_DIR / "PACKAGED")
APPIMAGE = os.environ.get("APPIMAGE", "") if PACKAGED == "appimage" else ""
# Which system this is: tools list the ones they work on in tool.json "platforms" (default: linux only)
PLATFORM = next((name for name in ("linux", "freebsd", "openbsd", "netbsd") if sys.platform.startswith(name)), sys.platform)

if len(sys.argv) > 1 and sys.argv[1] in ("--version", "-V"):
    print("School Tools %s%s" % (VERSION, " (%s)" % PACKAGED if PACKAGED else ""))
    sys.exit(0)

GTK_HELP = """School Tools needs GTK for Python, which isn't installed on this laptop.

Install it, then open School Tools again:
  Ubuntu / Mint / Debian:  sudo apt install python3-gi gir1.2-gtk-3.0
  Fedora:                  sudo dnf install python3-gobject gtk3
  Arch / EndeavourOS:      sudo pacman -S --needed python-gobject gtk3
  openSUSE:                sudo zypper install python3-gobject-Gdk typelib-1_0-Gtk-3_0
  Gentoo:                  sudo emerge --ask dev-python/pygobject x11-libs/gtk+:3
  Void:                    sudo xbps-install python3-gobject gtk+3
  Chimera:                 doas apk add python-gobject gtk+3
  Slackware:               a full install has it; otherwise: slackpkg install pygobject3 gtk+3
  Alpine:                  doas apk add py3-gobject3 gtk+3.0
  FreeBSD:                 sudo pkg install devel/py-gobject3 x11-toolkits/gtk30
  OpenBSD:                 doas pkg_add py3-gobject3 gtk+3
On a live USB (Arch-based) use  sudo pacman -Sy python-gobject gtk3  instead.
More help (NixOS too) is in README.txt."""


def show_missing_gtk():
    for cmd in (["zenity", "--error", "--no-wrap", "--text", GTK_HELP],
                ["kdialog", "--error", GTK_HELP],
                ["xmessage", "-center", GTK_HELP]):
        try:
            subprocess.run(cmd, check=False)
            break
        except FileNotFoundError:
            continue
    print(GTK_HELP, file=sys.stderr)
    sys.exit(1)


try:
    import gi
    gi.require_version("Gtk", "3.0")
    gi.require_version("Gdk", "3.0")   # without this, laptops that also have GTK 4 load the wrong Gdk
    from gi.repository import Gdk, GLib, Gtk
except (ImportError, ValueError):
    show_missing_gtk()


def first_icon(*names):
    """First icon name the current theme has, so it looks right on any desktop."""
    theme = Gtk.IconTheme.get_default()
    for name in names:
        if name and theme.has_icon(name):
            return name
    return names[-1]


def load_tools():
    tools = []
    for meta_file in sorted(TOOLS_DIR.glob("*/tool.json")):
        try:
            meta = json.loads(meta_file.read_text(encoding="utf-8"))
        except (OSError, ValueError) as err:
            print(f"Skipping {meta_file}: {err}", file=sys.stderr)
            continue
        if not (meta_file.parent / meta.get("script", "run.sh")).is_file():
            print(f"Skipping {meta_file.parent.name}: script not found", file=sys.stderr)
            continue
        if PLATFORM not in meta.get("platforms", ["linux"]):
            continue    # doesn't work on this system (e.g. Linux-only tools on FreeBSD)
        tools.append((meta_file.parent, meta))
    tools.sort(key=lambda t: (t[1].get("order", 100), t[1].get("name", t[0].name)))
    return tools


class ToolPage(Gtk.Box):
    """The right-hand side for one tool: description, form, button, status and details."""

    def __init__(self, folder, meta):
        super().__init__(orientation=Gtk.Orientation.VERTICAL, spacing=12, border_width=18)
        self.folder, self.meta = folder, meta
        self.proc = None
        self.last_status = ""
        self.fields = []

        title = Gtk.Label(xalign=0)
        title.set_markup("<b>%s</b>" % GLib.markup_escape_text(meta.get("name", folder.name)))
        self.pack_start(title, False, False, 0)
        if meta.get("description"):
            desc = Gtk.Label(label=meta["description"], xalign=0, wrap=True, max_width_chars=60)
            desc.get_style_context().add_class("dim-label")
            self.pack_start(desc, False, False, 0)

        grid = Gtk.Grid(column_spacing=12, row_spacing=6, margin_top=6)
        row = 0
        for field in meta.get("inputs", []):
            kind = field.get("type", "text")
            if kind == "check":
                check = Gtk.CheckButton(label=field.get("label", field["id"]), active=bool(field.get("default")))
                check.get_child().set_line_wrap(True)
                grid.attach(check, 0, row, 2, 1)
                self.fields.append((field, check))
                row += 1
                continue
            label = Gtk.Label(label="_%s:" % field.get("label", field["id"]), xalign=0, use_underline=True)
            if kind == "choice":
                combo = Gtk.ComboBoxText(hexpand=True)
                for option in field.get("options", []):
                    combo.append(option["value"], option.get("label", option["value"]))
                combo.set_active(0)
                label.set_mnemonic_widget(combo)
                grid.attach(label, 0, row, 1, 1)
                grid.attach(combo, 1, row, 1, 1)
                self.fields.append((field, combo))
                row += 1
                continue
            if kind == "folder":
                chooser = Gtk.FileChooserButton(title=field.get("label", field["id"]),
                                                action=Gtk.FileChooserAction.SELECT_FOLDER, hexpand=True)
                start = os.path.expanduser(field.get("default", "~"))
                if not os.path.isdir(start):
                    start = str(Path.home())
                chooser.set_current_folder(start)
                chooser.set_filename(start)
                label.set_mnemonic_widget(chooser)
                grid.attach(label, 0, row, 1, 1)
                grid.attach(chooser, 1, row, 1, 1)
                self.fields.append((field, chooser))
                row += 1
                continue
            entry = Gtk.Entry(hexpand=True, activates_default=True)
            entry.set_placeholder_text(field.get("placeholder", ""))
            if field.get("type") == "password":
                entry.set_visibility(False)
                entry.set_input_purpose(Gtk.InputPurpose.PASSWORD)
            label.set_mnemonic_widget(entry)
            grid.attach(label, 0, row, 1, 1)
            grid.attach(entry, 1, row, 1, 1)
            row += 1
            if field.get("type") == "password":
                show = Gtk.CheckButton(label="Show password")
                show.connect("toggled", lambda button, e=entry: e.set_visibility(button.get_active()))
                grid.attach(show, 1, row, 1, 1)
                row += 1
            self.fields.append((field, entry))
        if row:
            self.pack_start(grid, False, False, 0)

        buttons = Gtk.ButtonBox(layout_style=Gtk.ButtonBoxStyle.END)
        self.run_button = Gtk.Button(label=meta.get("button", "Run"), can_default=True)
        self.run_button.connect("clicked", self.on_run)
        buttons.add(self.run_button)
        self.pack_start(buttons, False, False, 0)

        status = Gtk.Box(spacing=8)
        self.spinner = Gtk.Spinner()
        self.status_icon = Gtk.Image()
        self.status_label = Gtk.Label(xalign=0, wrap=True, selectable=True)
        status.pack_start(self.spinner, False, False, 0)
        status.pack_start(self.status_icon, False, False, 0)
        status.pack_start(self.status_label, True, True, 0)
        self.pack_start(status, False, False, 0)

        self.details = Gtk.Expander(label="Details")
        self.log = Gtk.TextView(editable=False, cursor_visible=False, monospace=True,
                                wrap_mode=Gtk.WrapMode.WORD_CHAR, left_margin=6, right_margin=6,
                                top_margin=4, bottom_margin=4)
        scroller = Gtk.ScrolledWindow(shadow_type=Gtk.ShadowType.IN, min_content_height=140, vexpand=True)
        scroller.add(self.log)
        copy_row = Gtk.ButtonBox(layout_style=Gtk.ButtonBoxStyle.END)
        self.copy_button = Gtk.Button(label="Copy")
        self.copy_button.set_tooltip_text("Copy the details, e.g. to send to someone helping you")
        self.copy_button.connect("clicked", self.on_copy)
        copy_row.add(self.copy_button)
        details_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        details_box.pack_start(scroller, True, True, 0)
        details_box.pack_start(copy_row, False, False, 0)
        self.details.add(details_box)
        self.pack_start(self.details, True, True, 0)

    def make_default(self):
        """Pressing Enter in a field clicks this page's button."""
        self.run_button.grab_default()

    def set_status(self, text, kind=None):
        self.status_label.set_text(text)
        if kind == "ok":
            self.status_icon.set_from_icon_name(first_icon("emblem-ok-symbolic", "object-select-symbolic", "dialog-information"), Gtk.IconSize.MENU)
        elif kind == "error":
            self.status_icon.set_from_icon_name(first_icon("dialog-error-symbolic", "dialog-error"), Gtk.IconSize.MENU)
        else:
            self.status_icon.clear()

    def set_busy(self, busy):
        self.run_button.set_sensitive(not busy)
        for _field, widget in self.fields:
            widget.set_sensitive(not busy)
        if busy:
            self.spinner.start()
            self.spinner.show()
            self.status_icon.clear()
        else:
            self.spinner.stop()
            self.spinner.hide()

    def append_log(self, text):
        buf = self.log.get_buffer()
        buf.insert(buf.get_end_iter(), text + "\n")
        self.log.scroll_to_mark(buf.get_insert(), 0, False, 0, 0)

    def on_run(self, *_args):
        if self.proc:
            return
        env = dict(os.environ, TOOL_GUI="1")
        for field, widget in self.fields:
            kind = field.get("type", "text")
            if kind == "check":
                value = "1" if widget.get_active() else "0"
                if field.get("required") and value == "0":
                    self.set_status("Tick “%s” first." % field.get("label", field["id"]), "error")
                    widget.grab_focus()
                    return
            elif kind == "choice":
                value = widget.get_active_id() or ""
            elif kind == "folder":
                value = widget.get_filename() or widget.get_current_folder() or ""
                if field.get("required") and not value:
                    self.set_status("Choose %s first." % field.get("label", field["id"]).lower(), "error")
                    widget.grab_focus()
                    return
            else:
                value = widget.get_text()
                if field.get("strip_spaces"):
                    value = "".join(value.split())
                if field.get("required") and not value:
                    self.set_status("Enter your %s." % field.get("label", field["id"]).lower(), "error")
                    widget.grab_focus()
                    return
            env["TOOL_" + field["id"].upper()] = value

        script = self.folder / self.meta.get("script", "run.sh")
        if script.suffix == ".sh":
            if not shutil.which("bash"):
                hint = {"freebsd": "sudo pkg install bash", "openbsd": "doas pkg_add bash"}.get(PLATFORM, "install the bash package")
                self.set_status("This tool needs bash, which isn't installed. In a terminal: %s" % hint, "error")
                return
            cmd = ["bash", str(script)]
        elif script.suffix == ".py":
            cmd = [sys.executable, str(script)]
        else:
            cmd = [str(script)]

        self.log.get_buffer().set_text("")
        self.last_status = ""
        self.set_busy(True)
        self.set_status("Starting...")
        try:
            self.proc = subprocess.Popen(cmd, cwd=self.folder, env=env, stdin=subprocess.DEVNULL,
                                         stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                                         errors="replace", bufsize=1, start_new_session=True)
        except OSError as err:
            self.set_busy(False)
            self.set_status("Couldn't start the tool: %s" % err, "error")
            return
        threading.Thread(target=self.read_output, args=(self.proc,), daemon=True).start()

    def read_output(self, proc):
        for line in proc.stdout:
            GLib.idle_add(self.on_line, line.rstrip("\n"))
        GLib.idle_add(self.on_done, proc.wait())

    def on_line(self, line):
        if line.startswith("@status "):
            self.last_status = line[len("@status "):]
            self.set_status(self.last_status)
            self.append_log(self.last_status)
        else:
            self.append_log(line)
        return False

    def on_done(self, returncode):
        self.proc = None
        self.set_busy(False)
        if returncode == 0:
            self.set_status(self.last_status or "Done.", "ok")
            for field, widget in self.fields:
                if field.get("type") == "password":
                    widget.set_text("")
            if self.meta.get("show_details"):
                self.details.set_expanded(True)
        else:
            self.set_status(self.last_status or "Something went wrong. Open Details to see why.", "error")
            self.details.set_expanded(True)
        return False

    def on_copy(self, _button):
        buf = self.log.get_buffer()
        text = buf.get_text(buf.get_start_iter(), buf.get_end_iter(), False)
        Gtk.Clipboard.get(Gdk.SELECTION_CLIPBOARD).set_text(text, -1)
        self.copy_button.set_label("Copied")
        GLib.timeout_add(1500, lambda: (self.copy_button.set_label("Copy"), False)[1])

    def stop(self):
        if self.proc:
            try:
                os.killpg(self.proc.pid, signal.SIGTERM)
            except ProcessLookupError:
                pass


def desktop_exec_quote(arg):
    """Quote one argument for the Exec= line of a .desktop file."""
    inner = arg.replace("\\", "\\\\").replace('"', '\\"').replace("`", "\\`").replace("$", "\\$")
    return '"%s"' % inner.replace("\\", "\\\\").replace("%", "%%")


class MainWindow(Gtk.Window):
    def __init__(self, tools):
        super().__init__(title="School Tools")
        self.set_default_size(700, 460)
        self.set_icon_name(first_icon("school-tools", "applications-system", "preferences-system", "system-run"))
        if ICON_FILE.exists():
            try:
                self.set_icon_from_file(str(ICON_FILE))
            except GLib.Error:
                pass
        self.pages = []

        outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        body = Gtk.Box()
        self.stack = Gtk.Stack()
        self.listbox = Gtk.ListBox(selection_mode=Gtk.SelectionMode.BROWSE)

        for folder, meta in tools:
            page = ToolPage(folder, meta)
            self.stack.add_named(page, folder.name)
            self.pages.append(page)
            row = Gtk.ListBoxRow()
            row.page = page
            box = Gtk.Box(spacing=8, border_width=6)
            icon = Gtk.Image.new_from_icon_name(first_icon(meta.get("icon"), "applications-system", "system-run"), Gtk.IconSize.LARGE_TOOLBAR)
            box.pack_start(icon, False, False, 0)
            box.pack_start(Gtk.Label(label=meta.get("name", folder.name), xalign=0), True, True, 0)
            row.add(box)
            self.listbox.add(row)
        if not tools:
            empty = Gtk.Label(label="No tools found.\nPut tool folders in:\n%s" % TOOLS_DIR, justify=Gtk.Justification.CENTER)
            self.stack.add_named(empty, "empty")

        self.listbox.connect("row-selected", self.on_row_selected)
        side = Gtk.ScrolledWindow(hscrollbar_policy=Gtk.PolicyType.NEVER, width_request=190)
        side.add(self.listbox)
        body.pack_start(side, False, False, 0)
        body.pack_start(Gtk.Separator(orientation=Gtk.Orientation.VERTICAL), False, False, 0)
        body.pack_start(self.stack, True, True, 0)
        outer.pack_start(body, True, True, 0)
        outer.pack_start(Gtk.Separator(), False, False, 0)

        actions = Gtk.Box(spacing=6, border_width=8)
        self.menu_button = Gtk.Button(label="Add to applications menu")
        self.menu_button.connect("clicked", self.on_add_to_menu)
        close = Gtk.Button(label="_Close", use_underline=True)
        close.connect("clicked", lambda *_: self.close())
        actions.pack_start(self.menu_button, False, False, 0)
        actions.pack_end(close, False, False, 0)
        outer.pack_start(actions, False, False, 0)

        self.add(outer)
        self.connect("delete-event", self.on_delete)
        first = self.listbox.get_row_at_index(0)
        if first:
            self.listbox.select_row(first)

    def show_all(self):
        super().show_all()
        for page in self.pages:
            page.spinner.hide()
        if self.in_menu():
            self.menu_button.hide()

    def on_row_selected(self, _listbox, row):
        if row:
            self.stack.set_visible_child(row.page)
            row.page.make_default()

    def in_menu(self):
        if PACKAGED in ("deb", "rpm"):
            return True          # the package already put it in the menu
        target = APPIMAGE or str(APP_DIR / "school-tools.py")
        return bool(target) and target in read_text(MENU_FILE)

    def on_add_to_menu(self, _button):
        if APPIMAGE:
            command = desktop_exec_quote(APPIMAGE)       # the AppImage file itself, not its temporary mount
        else:
            command = "%s %s" % (desktop_exec_quote(sys.executable), desktop_exec_quote(str(APP_DIR / "school-tools.py")))
        icon = first_icon("applications-system", "preferences-system", "system-run")
        try:
            if ICON_FILE.exists():
                icon_dir = DATA_HOME / "icons" / "hicolor" / "scalable" / "apps"
                icon_dir.mkdir(parents=True, exist_ok=True)
                (icon_dir / "school-tools.svg").write_bytes(ICON_FILE.read_bytes())
                icon = "school-tools"
        except OSError:
            pass
        entry = "\n".join([
            "[Desktop Entry]",
            "Type=Application",
            "Name=School Tools",
            "Comment=Linux helpers for school: Wi-Fi, school apps, OneDrive, Minecraft Education and more",
            "Exec=%s" % command,
            "Icon=%s" % icon,
            "Terminal=false",
            "Categories=Utility;",
            "",
        ])
        try:
            MENU_FILE.parent.mkdir(parents=True, exist_ok=True)
            MENU_FILE.write_text(entry, encoding="utf-8")
        except OSError as err:
            self.menu_button.set_label("Couldn't add: %s" % err.strerror)
            return
        self.menu_button.set_label("Added to applications menu")
        self.menu_button.set_sensitive(False)

    def on_delete(self, *_args):
        for page in self.pages:
            page.stop()
        Gtk.main_quit()
        return False


def main():
    signal.signal(signal.SIGINT, signal.SIG_DFL)
    GLib.set_prgname("school-tools")
    GLib.set_application_name("School Tools")
    win = MainWindow(load_tools())
    win.show_all()
    Gtk.main()


if __name__ == "__main__":
    main()
