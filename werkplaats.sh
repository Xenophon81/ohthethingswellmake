#!/usr/bin/env bash
# Business in a Box — zelfstandige GTK-proefversie voor LMDE 7.
set -u
if [ "${1:-}" = '--help' ] || [ "${1:-}" = '-h' ]; then
  printf 'Gebruik: bash werkplaats.sh [--check|--help]\n'
  printf 'Zonder opties opent de grafische werkplaats.\n'
  exit 0
fi
if [ "${1:-}" != '--check' ] && ! /usr/bin/python3 -c 'import gi; gi.require_version("Gtk", "3.0"); gi.require_version("Vte", "2.91"); from gi.repository import Gtk, Vte' >/dev/null 2>&1; then
  if ! command -v zenity >/dev/null 2>&1 || ! command -v pkexec >/dev/null 2>&1; then
    printf '%s\n' 'Grafische vereisten ontbreken. Installeer python3-gi, gir1.2-gtk-3.0 en gir1.2-vte-2.91 en start opnieuw.' >&2
    exit 1
  fi
  if [ ! -r /etc/os-release ]; then printf '%s\n' 'Linux-versie onbekend.' >&2; exit 1; fi
  . /etc/os-release
  if [ "${ID:-}" != linuxmint ] || [ "${VERSION_ID:-}" != 7 ] || [[ " ${ID_LIKE:-} " != *' debian '* ]]; then
    printf '%s\n' 'Automatische installatie van de grafische vereisten is alleen beschikbaar op LMDE 7.' >&2
    exit 1
  fi
  if ! zenity --question --title='Business in a Box' --width=500 --text='Voor het venster zijn enkele grafische onderdelen nodig. Wil je die nu installeren? Je krijgt een grafische wachtwoordvraag.'; then exit 0; fi
  biab_log=$(mktemp)
  pkexec /bin/bash -c 'export DEBIAN_FRONTEND=noninteractive; apt-get update && apt-get install -y python3-gi gir1.2-gtk-3.0 gir1.2-vte-2.91' >"$biab_log" 2>&1 &
  biab_pid=$!
  while kill -0 "$biab_pid" 2>/dev/null; do printf '# Grafische onderdelen installeren…\n'; sleep 1; done | zenity --progress --pulsate --auto-close --no-cancel --title='Business in a Box' --text='Grafische onderdelen installeren…' >/dev/null 2>&1 || true
  if ! wait "$biab_pid"; then
    zenity --error --title='Business in a Box' --text="Installatie van de grafische onderdelen is mislukt. Logbestand: $biab_log" || true
    exit 1
  fi
  rm -f -- "$biab_log"
fi
exec /usr/bin/python3 - "$@" <<'BIAB_PYTHON'
#!/usr/bin/env python3
"""Business in a Box: een eerste grafische werkplaats voor LMDE 7."""
import os
import shutil
import subprocess
import sys
import threading
from pathlib import Path


def aanwezig(naam):
    return bool(shutil.which(naam) or (naam == 'hermes' and (Path.home() / '.local/bin/hermes').is_file() and os.access(Path.home() / '.local/bin/hermes', os.X_OK)))


def status_tekst():
    regels = ['CONTROLE VAN DE WERKPLAATS', '']
    for naam in ('git', 'gh', 'curl', 'docker', 'ddev', 'code', 'hermes'):
        regels.append(('[gevonden] ' if aanwezig(naam) else '[niet gevonden] ') + naam)
    regels.append('\nEen gevonden opdracht bewijst niet dat de dienst werkt of is verbonden.')
    return '\n'.join(regels)


if '--check' in sys.argv:
    print(status_tekst())
    sys.exit(0)

try:
    import gi
    gi.require_version('Gtk', '3.0')
    gi.require_version('Vte', '2.91')
    from gi.repository import Gtk, Gdk, GLib, Vte
except (ImportError, ValueError) as exc:
    print('De grafische hulpmiddelen ontbreken:', exc, file=sys.stderr)
    print('Installeer python3-gi, gir1.2-gtk-3.0 en gir1.2-vte-2.91 en probeer opnieuw.', file=sys.stderr)
    sys.exit(1)


def lmde7():
    gegevens = {}
    try:
        for regel in Path('/etc/os-release').read_text().splitlines():
            if '=' in regel and not regel.startswith('#'):
                k, v = regel.split('=', 1)
                gegevens[k] = v.strip().strip('"\'')
    except OSError:
        return False
    return (gegevens.get('ID') == 'linuxmint' and gegevens.get('VERSION_ID') == '7'
            and 'debian' in gegevens.get('ID_LIKE', '').split())


# Deze commando's zijn vaste instructies. Geen tekst uit de interface wordt
# erin ingevoegd; PolicyKit vraagt zelf om de beheerdersauthenticatie.
BASIS = '''export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y git curl ca-certificates gnupg gh'''
DOCKER = '''export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y ca-certificates curl gnupg
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/biab-docker.asc
chmod a+r /etc/apt/keyrings/biab-docker.asc
printf 'Types: deb\\nURIs: https://download.docker.com/linux/debian\\nSuites: trixie\\nComponents: stable\\nArchitectures: %s\\nSigned-By: /etc/apt/keyrings/biab-docker.asc\\n' "$(dpkg --print-architecture)" > /etc/apt/sources.list.d/biab-docker.sources
apt-get update
apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin'''
DDEV = '''export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y ca-certificates curl
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://packages.ddev.com/public/gpg.key -o /etc/apt/keyrings/biab-ddev.asc
chmod a+r /etc/apt/keyrings/biab-ddev.asc
printf 'Types: deb\\nURIs: https://packages.ddev.com/public/deb/ubuntu\\nSuites: stable\\nComponents: main\\nSigned-By: /etc/apt/keyrings/biab-ddev.asc\\n' > /etc/apt/sources.list.d/biab-ddev.sources
apt-get update
apt-get install -y ddev'''
VSCODE = '''export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y ca-certificates curl
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://packages.microsoft.com/keys/microsoft.asc -o /etc/apt/keyrings/biab-microsoft.asc
chmod a+r /etc/apt/keyrings/biab-microsoft.asc
printf 'Types: deb\\nURIs: https://packages.microsoft.com/repos/code\\nSuites: stable\\nComponents: main\\nArchitectures: %s\\nSigned-By: /etc/apt/keyrings/biab-microsoft.asc\\n' "$(dpkg --print-architecture)" > /etc/apt/sources.list.d/biab-vscode.sources
apt-get update
apt-get install -y code'''
HERMES = '''set -euo pipefail
tmp=$(mktemp)
trap 'rm -f -- "$tmp"' EXIT
curl -fsSL https://hermes-agent.nousresearch.com/install.sh -o "$tmp"
bash "$tmp"'''


class Werkplaats(Gtk.Window):
    def __init__(self):
        super().__init__(title='Business in a Box')
        self.set_default_size(850, 720)
        self.set_border_width(18)
        self.busy = False
        self.current = ''
        self.rows = {}
        self.buttons = []
        self.suite_dir = None
        self.connect('delete-event', self.on_delete)
        self.connect('key-press-event', self.on_key)

        provider = Gtk.CssProvider()
        provider.load_from_data(b'''\n            .biab-title {font-size: 24px; font-weight: bold;}\n            .biab-subtitle {color: #666;}\n            .biab-heading {font-size: 16px; font-weight: bold;}\n            .biab-description {color: #666;}\n            .biab-ok {color: #168039; font-weight: bold;}\n            .biab-missing {color: #c62929; font-weight: bold;}\n            .biab-neutral {color: #666; font-weight: bold;}\n        ''')
        Gtk.StyleContext.add_provider_for_screen(Gdk.Screen.get_default(), provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)

        outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        self.add(outer)
        title = Gtk.Label(label='Business in a Box', xalign=0)
        title.get_style_context().add_class('biab-title')
        outer.pack_start(title, False, False, 0)
        subtitle = Gtk.Label(label='Bereid je digitale werkplaats voor, stap voor stap.', xalign=0)
        subtitle.get_style_context().add_class('biab-subtitle')
        outer.pack_start(subtitle, False, False, 0)

        scroll = Gtk.ScrolledWindow()
        scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        outer.pack_start(scroll, True, True, 0)
        content = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        content.set_border_width(2)
        scroll.add(content)

        self.heading(content, 'Hulpmiddelen installeren')
        self.add_row(content, 'basis', 'Basisgereedschap', 'Git, curl en GitHub CLI', 'Installeren', lambda *_: self.install('Basisgereedschap', BASIS))
        self.add_row(content, 'docker', 'Docker Engine', 'De basis voor lokale containers', 'Installeren', lambda *_: self.install('Docker Engine', DOCKER))
        self.add_row(content, 'groep', 'Docker-toegang', 'Actief na opnieuw aanmelden', 'Instellen', self.docker_groep)
        self.add_row(content, 'ddev', 'DDEV', 'Lokale ontwikkelomgeving voor Drupal', 'Installeren', lambda *_: self.install('DDEV', DDEV))
        self.add_row(content, 'code', 'VS Code', 'Bekijk en bewerk je projectbestanden', 'Installeren', lambda *_: self.install('VS Code', VSCODE))
        self.add_row(content, 'hermes', 'Hermes Agent', 'Je digitale collega', 'Installeren', self.install_hermes)
        self.heading(content, 'Accounts en verbindingen')
        self.add_row(content, 'github', 'GitHub en SSH', 'Aanmelden via GitHub CLI', 'Verbinden', self.github)
        self.add_row(content, 'ai', 'Hermes en AI-dienst', 'Model en toegang configureren', 'Instellen', self.hermes_setup)
        self.add_row(content, 'onedrive', 'OneDrive', 'Koppeling volgt in een volgende versie', 'Binnenkort', None)
        self.add_row(content, 'mailchimp', 'Mailchimp', 'Koppeling volgt in een volgende versie', 'Binnenkort', None)
        self.heading(content, 'Suite Gent — lokaal project')
        self.add_row(content, 'suite', 'Drupal-werkmap', 'Kies een bestaande lokale projectmap', 'Kiezen', self.kies_suite)
        buttonbox = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        content.pack_start(buttonbox, False, False, 3)
        self.suite_label = Gtk.Label(label='Nog geen projectmap gekozen', xalign=0)
        self.suite_label.set_ellipsize(3)
        buttonbox.pack_start(self.suite_label, True, True, 0)
        self.open_btn = Gtk.Button(label='Open in VS Code')
        self.open_btn.connect('clicked', self.open_suite)
        self.open_btn.set_sensitive(False)
        buttonbox.pack_start(self.open_btn, False, False, 0)
        self.start_btn = Gtk.Button(label='Start DDEV')
        self.start_btn.connect('clicked', self.start_suite)
        self.start_btn.set_sensitive(False)
        buttonbox.pack_start(self.start_btn, False, False, 0)

        self.status = Gtk.Label(label='Klaar. Kies een onderdeel om te beginnen.', xalign=0)
        self.status.set_line_wrap(True)
        outer.pack_start(self.status, False, False, 0)
        self.progress = Gtk.ProgressBar()
        self.progress.set_no_show_all(True)
        outer.pack_start(self.progress, False, False, 0)
        self.details = Gtk.Expander(label='Technische details')
        outer.pack_start(self.details, False, False, 0)
        pane = Gtk.ScrolledWindow()
        pane.set_size_request(-1, 150)
        self.terminal = Vte.Terminal()
        self.terminal.set_scrollback_lines(2000)
        self.terminal.connect('child-exited', self.child_done)
        pane.add(self.terminal)
        self.details.add(pane)
        footer = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        outer.pack_start(footer, False, False, 0)
        refresh = Gtk.Button(label='Status verversen')
        refresh.connect('clicked', lambda *_: self.ververs())
        footer.pack_start(refresh, False, False, 0)
        close = Gtk.Button(label='Afsluiten')
        close.connect('clicked', lambda *_: self.on_delete())
        footer.pack_end(close, False, False, 0)
        self.connect('destroy', Gtk.main_quit)
        self.show_all()
        self.progress.hide()
        self.ververs()

    def heading(self, box, title):
        label = Gtk.Label(label=title, xalign=0)
        label.get_style_context().add_class('biab-heading')
        label.set_margin_top(8)
        box.pack_start(label, False, False, 0)

    def add_row(self, box, key, title, description, button_text, action):
        row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        box.pack_start(row, False, False, 2)
        text = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=1)
        text.pack_start(Gtk.Label(label=title, xalign=0), False, False, 0)
        desc = Gtk.Label(label=description, xalign=0)
        desc.get_style_context().add_class('biab-description')
        text.pack_start(desc, False, False, 0)
        row.pack_start(text, True, True, 0)
        lamp = Gtk.Label(xalign=0)
        lamp.set_width_chars(17)
        row.pack_start(lamp, False, False, 0)
        button = Gtk.Button(label=button_text)
        if action:
            button.connect('clicked', action)
            self.buttons.append(button)
        else:
            button.set_sensitive(False)
        row.pack_start(button, False, False, 0)
        self.rows[key] = lamp

    def set_lamp(self, key, state, text):
        label = self.rows[key]
        label.set_text('●  ' + text)
        ctx = label.get_style_context()
        for old in ('biab-ok', 'biab-missing', 'biab-neutral'):
            ctx.remove_class(old)
        ctx.add_class({'ok': 'biab-ok', 'missing': 'biab-missing'}.get(state, 'biab-neutral'))

    def ververs(self):
        tools = {'basis': all(aanwezig(x) for x in ('git','curl','gh')), 'docker': aanwezig('docker'),
                 'ddev': aanwezig('ddev'), 'code': aanwezig('code'), 'hermes': aanwezig('hermes')}
        for key, found in tools.items():
            self.set_lamp(key, 'ok' if found else 'missing', 'Gevonden' if found else 'Niet gevonden')
        try:
            groups = subprocess.check_output(['id','-nG'], text=True, timeout=3).split()
        except (OSError, subprocess.SubprocessError):
            groups = []
        self.set_lamp('groep', 'ok' if 'docker' in groups else 'missing', 'Groep actief' if 'docker' in groups else 'Niet actief')
        for key in ('ai','onedrive','mailchimp'):
            self.set_lamp(key, 'neutral', 'Niet gecontroleerd' if key == 'ai' else 'Volgt')
        self.set_lamp('suite', 'ok' if self.suite_dir else 'neutral', 'Map gekozen' if self.suite_dir else 'Niet gekozen')
        self.set_lamp('github', 'neutral', 'Controleren…' if aanwezig('gh') else 'CLI ontbreekt')
        if aanwezig('gh'):
            threading.Thread(target=self.github_status, daemon=True).start()

    def github_status(self):
        try:
            result = subprocess.run(['gh','auth','status','--active'], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=4)
            found = result.returncode == 0
        except (OSError, subprocess.SubprocessError):
            found = False
        GLib.idle_add(self.set_lamp, 'github', 'ok' if found else 'neutral', 'Aangemeld' if found else 'Niet bevestigd')

    def dialog(self, title, message, question=False):
        dialog = Gtk.MessageDialog(transient_for=self, flags=Gtk.DialogFlags.MODAL,
            message_type=Gtk.MessageType.QUESTION if question else Gtk.MessageType.INFO,
            buttons=Gtk.ButtonsType.OK_CANCEL if question else Gtk.ButtonsType.OK, text=title)
        dialog.format_secondary_text(message)
        result = dialog.run()
        dialog.destroy()
        return result == Gtk.ResponseType.OK

    def set_busy(self, busy):
        self.busy = busy
        for btn in self.buttons:
            btn.set_sensitive(not busy)
        self.open_btn.set_sensitive(not busy and self.suite_dir is not None)
        self.start_btn.set_sensitive(not busy and self.suite_dir is not None)
        self.progress.set_visible(busy)
        if busy:
            GLib.timeout_add(130, self.pulse)

    def pulse(self):
        if not self.busy: return False
        self.progress.pulse()
        return True

    def start_process(self, title, argv, cwd=None, interactief=False):
        if self.busy: return
        self.current = title
        self.set_busy(True)
        self.status.set_text(title + ' bezig… ' + ('Volg de vragen onder Technische details.' if interactief else 'De voortgang staat onder Technische details.'))
        if interactief:
            self.details.set_expanded(True)
        self.terminal.reset(True, True)
        try:
            self.terminal.spawn_async(Vte.PtyFlags.DEFAULT, cwd or str(Path.home()), argv, None,
                GLib.SpawnFlags.SEARCH_PATH, None, None, -1, None, self.spawned, None)
        except (GLib.Error, TypeError) as exc:
            self.set_busy(False)
            self.status.set_text('Kon niet starten: ' + str(exc))
            self.details.set_expanded(True)

    def spawned(self, terminal, pid, error, *args):
        if error:
            self.set_busy(False)
            self.status.set_text('Kon niet starten: ' + str(error))
            self.details.set_expanded(True)

    def child_done(self, terminal, status):
        if not self.busy: return
        self.set_busy(False)
        try: code = os.waitstatus_to_exitcode(status)
        except ValueError: code = status
        if code == 0:
            self.status.set_text(self.current + ' afgerond. Controleer het resultaat.')
        else:
            self.status.set_text(self.current + f' niet afgerond (code {code}). Bekijk de technische details.')
            self.details.set_expanded(True)
        self.ververs()

    def install(self, title, script):
        if not lmde7() or os.geteuid() == 0:
            self.dialog('Installatie niet gestart', 'Deze proefversie installeert alleen op LMDE 7 en moet als gewone gebruiker worden gestart.')
            return
        if not shutil.which('pkexec'):
            self.dialog('Installatie niet gestart', 'PolicyKit (pkexec) is niet beschikbaar.')
            return
        if not self.dialog(title + ' installeren?', 'Je krijgt een grafische vraag om je Mint-wachtwoord. De installatie kan enkele minuten duren.', True): return
        self.start_process(title, ['pkexec','/bin/bash','-euo','pipefail','-c',script])

    def docker_groep(self, *_):
        if not lmde7() or os.geteuid() == 0:
            self.dialog('Instellen niet gestart', 'Deze proefversie werkt voor een gewone gebruiker op LMDE 7.')
            return
        if not self.dialog('Docker-toegang instellen?', 'Dit geeft je gebruiker vergaande Docker-rechten in deze VM. Meld je daarna af en opnieuw aan.', True): return
        import pwd
        username = pwd.getpwuid(os.getuid()).pw_name
        self.start_process('Docker-toegang', ['pkexec','/usr/sbin/usermod','-aG','docker',username])

    def install_hermes(self, *_):
        if not lmde7() or os.geteuid() == 0:
            self.dialog('Installatie niet gestart', 'Deze proefversie installeert alleen op LMDE 7 als gewone gebruiker.')
            return
        if not aanwezig('curl'):
            self.dialog('Curl ontbreekt', 'Installeer eerst het basisgereedschap.')
            return
        if self.dialog('Hermes installeren?', 'De officiële installer van Nous Research wordt uitgevoerd. Eventuele vragen verschijnen in Technische details.', True):
            self.start_process('Hermes installeren', ['/bin/bash','-c',HERMES], interactief=True)

    def github(self, *_):
        if not aanwezig('gh'):
            self.dialog('GitHub CLI ontbreekt', 'Installeer eerst het basisgereedschap.')
            return
        if self.dialog('GitHub verbinden?', 'De GitHub-aanmelding opent in het onderste paneel en mogelijk in de browser. Volg daar de aanwijzingen.', True):
            self.start_process('GitHub aanmelden', ['gh','auth','login','--web','--git-protocol','ssh'], interactief=True)

    def hermes_setup(self, *_):
        path = shutil.which('hermes') or str(Path.home()/'.local/bin/hermes')
        if not os.path.isfile(path):
            self.dialog('Hermes ontbreekt', 'Installeer eerst Hermes.')
            return
        if self.dialog('AI-dienst instellen?', 'Hermes heeft voorlopig een eigen interactieve configuratie. Die verschijnt onder Technische details.', True):
            self.start_process('Hermes configureren', [path,'setup'], interactief=True)

    def kies_suite(self, *_):
        dialog = Gtk.FileChooserDialog(title='Kies de lokale Suite-projectmap', transient_for=self,
            action=Gtk.FileChooserAction.SELECT_FOLDER)
        dialog.add_buttons('Annuleren', Gtk.ResponseType.CANCEL, 'Kiezen', Gtk.ResponseType.OK)
        result = dialog.run()
        path = Path(dialog.get_filename()) if result == Gtk.ResponseType.OK else None
        dialog.destroy()
        if path is None: return
        if not (path/'composer.json').is_file():
            self.dialog('Geen Drupal-project', 'Deze map bevat geen composer.json. Kies de lokale Drupal-projectmap.')
            return
        self.suite_dir = path
        self.suite_label.set_text(str(path))
        self.open_btn.set_sensitive(True)
        self.start_btn.set_sensitive(True)
        self.set_lamp('suite', 'ok', 'Map gekozen')

    def open_suite(self, *_):
        if not self.suite_dir: return
        if not aanwezig('code'):
            self.dialog('VS Code ontbreekt', 'Installeer eerst VS Code.')
            return
        try:
            subprocess.Popen(['code',str(self.suite_dir)], start_new_session=True)
            self.status.set_text('Project geopend in VS Code.')
        except OSError as exc:
            self.dialog('Openen mislukt', str(exc))

    def start_suite(self, *_):
        if not self.suite_dir: return
        if not aanwezig('ddev') or not (self.suite_dir/'.ddev/config.yaml').is_file():
            self.dialog('DDEV niet klaar', 'DDEV of de DDEV-configuratie ontbreekt in deze map.')
            return
        if self.dialog('DDEV starten?', 'We starten het bestaande lokale project. Er worden geen databasegegevens geïmporteerd.', True):
            self.start_process('DDEV starten', ['ddev','start'], cwd=str(self.suite_dir), interactief=True)

    def on_key(self, widget, event):
        if event.keyval == Gdk.KEY_Escape:
            if self.details.get_expanded(): self.details.set_expanded(False)
            elif not self.busy: self.destroy()
            return True
        return False

    def on_delete(self, *args):
        if self.busy:
            self.dialog('Even wachten', 'Er is nog een opdracht bezig. Wacht tot deze klaar is.')
            return True
        self.destroy()
        return False


def main():
    if not Gtk.init_check()[0]:
        print('Geen grafische sessie beschikbaar.', file=sys.stderr)
        return 1
    win = Werkplaats()
    if '--self-test' in sys.argv:
        GLib.timeout_add(1000, lambda: (win.destroy(), False)[1])
    Gtk.main()
    return 0


if __name__ == '__main__':
    sys.exit(main())

BIAB_PYTHON
