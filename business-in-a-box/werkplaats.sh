#!/usr/bin/env bash
# Business in a Box — zelfstandige GTK-proefversie voor Linux Mint.
set -u
if [ "${1:-}" = '--help' ] || [ "${1:-}" = '-h' ]; then
  printf 'Gebruik: bash werkplaats.sh [--check|--help]\n'
  printf 'Zonder opties opent de grafische werkplaats.\n'
  exit 0
fi
if [ "${1:-}" != '--check' ] && [ "${1:-}" != '--install-desktop' ] && ! /usr/bin/python3 -c 'import gi; gi.require_version("Gtk", "3.0"); gi.require_version("Vte", "2.91"); from gi.repository import Gtk, Vte' >/dev/null 2>&1; then
  if ! command -v zenity >/dev/null 2>&1 || ! command -v pkexec >/dev/null 2>&1; then
    printf '%s\n' 'Grafische vereisten ontbreken. Installeer python3-gi, gir1.2-gtk-3.0 en gir1.2-vte-2.91 en start opnieuw.' >&2
    exit 1
  fi
  if [ ! -r /etc/os-release ]; then printf '%s\n' 'Linux-versie onbekend.' >&2; exit 1; fi
  . /etc/os-release
  if [ "${ID:-}" != linuxmint ] || ! { { [ "${VERSION_ID:-}" = 7 ] && [ "${ID_LIKE:-}" = debian ]; } || { [ "${VERSION_ID:-}" = 22.3 ] && [ "${UBUNTU_CODENAME:-}" = noble ] && [[ " ${ID_LIKE:-} " == *' ubuntu '* ]]; }; }; then
    printf '%s\n' 'Automatische installatie van de grafische vereisten is alleen beschikbaar op LMDE 7 en Linux Mint 22.3.' >&2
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
export BIAB_SCRIPT="$(readlink -f -- "$0")"
exec /usr/bin/python3 - "$@" <<'BIAB_PYTHON'
#!/usr/bin/env python3
"""Business in a Box: een eerste grafische werkplaats voor Linux Mint."""
import json
import os
import shutil
import subprocess
import sys
import threading
import webbrowser
from pathlib import Path
from urllib.parse import urlsplit


def maak_bureaubladstarter():
    bron = os.environ.get('BIAB_SCRIPT')
    if not bron or not Path(bron).is_file():
        raise OSError('Start de zelfstandige werkplaats om een snelkoppeling te maken.')
    home = Path.home()
    opslag = home / '.local/share/business-in-a-box'
    opslag.mkdir(parents=True, exist_ok=True)
    script = opslag / 'werkplaats.sh'
    if Path(bron).resolve() != script.resolve():
        shutil.copyfile(bron, script)
    script.chmod(0o755)
    icon = opslag / 'business-in-a-box.svg'
    icon.write_text('''<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 256 256">
<rect x="8" y="8" width="240" height="240" rx="48" fill="#23485a"/>
<path d="M52 91 128 53l76 38v77l-76 39-76-39z" fill="#e6b45e" stroke="#fff8e9" stroke-width="6" stroke-linejoin="round"/>
<path d="m52 91 76 40 76-40M128 131v76" fill="none" stroke="#fff8e9" stroke-width="6" stroke-linejoin="round"/>
<text x="128" y="108" text-anchor="middle" font-family="sans-serif" font-size="24" font-weight="bold" fill="#23485a">BIAB</text>
</svg>''', encoding='utf-8')
    try:
        desktop = subprocess.check_output(['xdg-user-dir', 'DESKTOP'], text=True, timeout=3).strip()
    except (OSError, subprocess.SubprocessError):
        desktop = str(home / 'Desktop')
    if not desktop or Path(desktop) == home:
        desktop = str(home / 'Desktop')
    map_pad = Path(desktop)
    map_pad.mkdir(parents=True, exist_ok=True)
    starter = map_pad / 'business-in-a-box.desktop'
    # Desktop Entry Exec quoting: escape backslash, double quote, backtick and dollar.
    pad = str(script).replace('\\', '\\\\').replace('"', '\\"').replace('`', '\\`').replace('$', '\\$').replace('%', '%%')
    icoon_pad = str(icon).replace('\\', '\\\\').replace('\n', '')
    starter.write_text('[Desktop Entry]\nType=Application\nName=Business in a Box\nComment=Open je digitale werkplaats\nExec=/bin/bash "' + pad + '"\nIcon=' + icoon_pad + '\nTerminal=false\nCategories=Development;\n', encoding='utf-8')
    starter.chmod(0o755)
    return starter


if '--install-desktop' in sys.argv:
    try:
        print('Bureaubladstarter gemaakt:', maak_bureaubladstarter())
    except OSError as exc:
        print('Bureaubladstarter maken mislukt:', exc, file=sys.stderr)
        sys.exit(1)
    sys.exit(0)


def aanwezig(naam):
    return bool(shutil.which(naam) or (naam == 'hermes' and (Path.home() / '.local/bin/hermes').is_file() and os.access(Path.home() / '.local/bin/hermes', os.X_OK)))


def lokale_ddev_url(project):
    result = subprocess.run(['ddev', 'describe', '-j'], cwd=str(project), text=True,
                            capture_output=True, timeout=20, check=True)
    data = json.loads(result.stdout)['raw']
    if data.get('status') != 'running':
        raise ValueError('Het DDEV-project draait niet. Start eerst DDEV.')
    url = data.get('primary_url', '')
    adres = urlsplit(url)
    host = (adres.hostname or '').lower()
    if (adres.scheme not in ('http', 'https') or adres.username or adres.password
            or not (host.endswith('.ddev.site') or host in ('localhost', '127.0.0.1', '::1'))):
        raise ValueError('DDEV gaf geen herkend lokaal websiteadres terug.')
    return url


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


def mint_editie():
    gegevens = {}
    try:
        for regel in Path('/etc/os-release').read_text().splitlines():
            if '=' in regel and not regel.startswith('#'):
                k, v = regel.split('=', 1)
                gegevens[k] = v.strip().strip('"\'')
    except OSError:
        return None
    if gegevens.get('ID') != 'linuxmint':
        return None
    if gegevens.get('VERSION_ID') == '7' and gegevens.get('ID_LIKE', '').split() == ['debian']:
        return 'lmde7'
    if gegevens.get('VERSION_ID') == '22.3' and gegevens.get('UBUNTU_CODENAME') == 'noble' and 'ubuntu' in gegevens.get('ID_LIKE', '').split():
        return 'mint223'
    return None


def lmde7():
    return mint_editie() == 'lmde7' 


def installatieprobleem():
    if os.geteuid() == 0:
        return 'Start de werkplaats als gewone gebruiker, zonder sudo. Voor installatie wordt later om je wachtwoord gevraagd.'
    if not mint_editie():
        try:
            gegevens = dict(regel.split('=', 1) for regel in Path('/etc/os-release').read_text().splitlines() if '=' in regel and not regel.startswith('#'))
            systeem = gegevens.get('PRETTY_NAME', 'onbekend').strip('"\'')
        except OSError:
            systeem = 'onbekend'
        return f'Deze proefversie ondersteunt LMDE 7 en Linux Mint 22.3. Gedetecteerd systeem: {systeem}. Controleer de versie met cat /etc/os-release.'
    return None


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
DOCKER_UBUNTU = '''if [ -f /etc/apt/sources.list.d/biab-docker.sources ] &&
  grep -qx 'URIs: https://download.docker.com/linux/debian' /etc/apt/sources.list.d/biab-docker.sources &&
  grep -qx 'Suites: noble' /etc/apt/sources.list.d/biab-docker.sources; then
  sed -i 's|^URIs: https://download.docker.com/linux/debian$|URIs: https://download.docker.com/linux/ubuntu|' /etc/apt/sources.list.d/biab-docker.sources
fi
''' + DOCKER.replace('https://download.docker.com/linux/debian', 'https://download.docker.com/linux/ubuntu').replace('Suites: trixie', 'Suites: noble')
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
        self.interactief = False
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

        tabs = Gtk.Notebook()
        outer.pack_start(tabs, True, True, 0)
        scroll = Gtk.ScrolledWindow()
        scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        tabs.append_page(scroll, Gtk.Label(label='Werkplaats'))
        content = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        content.set_border_width(2)
        scroll.add(content)

        self.heading(content, 'Hulpmiddelen installeren')
        self.add_row(content, 'basis', 'Basisgereedschap', 'Git, curl en GitHub CLI', 'Installeren', lambda *_: self.install('Basisgereedschap', BASIS))
        self.add_row(content, 'docker', 'Docker Engine', 'De basis voor lokale containers', 'Installeren', lambda *_: self.install('Docker Engine', DOCKER_UBUNTU if mint_editie() == 'mint223' else DOCKER))
        self.add_row(content, 'groep', 'Docker-toegang', 'Actief na opnieuw aanmelden', 'Instellen', self.docker_groep)
        self.add_row(content, 'ddev', 'DDEV', 'Lokale ontwikkelomgeving voor Drupal', 'Installeren', lambda *_: self.install('DDEV', DDEV))
        self.add_row(content, 'code', 'VS Code', 'Bekijk en bewerk je projectbestanden', 'Installeren', lambda *_: self.install('VS Code', VSCODE))
        self.add_row(content, 'hermes', 'Hermes Agent', 'Je digitale collega', 'Installeren', self.install_hermes)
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
        self.website_btn = Gtk.Button(label='Open lokale website')
        self.website_btn.connect('clicked', self.open_website)
        self.website_btn.set_sensitive(False)
        website_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        content.pack_start(website_box, False, False, 0)
        website_box.pack_end(self.website_btn, False, False, 0)

        secrets_scroll = Gtk.ScrolledWindow()
        secrets_scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        tabs.append_page(secrets_scroll, Gtk.Label(label='Secrets & privacy'))
        secrets = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        secrets.set_border_width(8)
        secrets_scroll.add(secrets)
        self.heading(secrets, 'Wachtwoordmanager')
        uitleg = Gtk.Label(label='Bewaar wachtwoorden en sleutels in je eigen wachtwoordmanager. De werkplaats slaat ze niet op. Koppelingen kun je later instellen.', xalign=0)
        uitleg.set_line_wrap(True)
        secrets.pack_start(uitleg, False, False, 4)
        keuze = Gtk.ComboBoxText()
        for optie in ('1Password', 'LastPass', 'Bitwarden', 'Handmatig / andere manager'):
            keuze.append_text(optie)
        keuze.set_active(0)
        secrets.pack_start(keuze, False, False, 0)
        uitleg_keuze = Gtk.Label(xalign=0)
        uitleg_keuze.set_line_wrap(True)
        secrets.pack_start(uitleg_keuze, False, False, 0)
        keuze.connect('changed', self.manager_gekozen, uitleg_keuze)
        self.manager_gekozen(keuze, uitleg_keuze)
        self.add_row(secrets, 'onepassword', '1Password', 'Open de app en meld je daar zelf aan', 'Openen', self.open_onepassword)
        self.add_row(secrets, 'opcli', '1Password CLI', 'Nodig voor een toekomstige koppeling met AI', 'Uitleg', self.op_uitleg)
        self.add_row(secrets, 'lastpass', 'LastPass CLI', 'Optionele interface voor LastPass', 'Uitleg', self.lastpass_uitleg)
        self.heading(secrets, 'Accounts en sleutels')
        self.add_row(secrets, 'ssh', 'SSH-sleutels', 'Beheer sleutels met de SSH-agent van 1Password', 'Uitleg', self.ssh_uitleg)
        self.add_row(secrets, 'github', 'GitHub', 'Aanmelding via GitHub CLI; controleer de opslag', 'Verbinden', self.github)
        self.add_row(secrets, 'ai', 'Hermes en AI-dienst', 'Eigen configuratie van Hermes; nog geen 1Password-koppeling', 'Instellen', self.hermes_setup)
        self.add_row(secrets, 'onedrive', 'OneDrive', 'Koppeling volgt in een volgende versie', 'Binnenkort', None)
        self.add_row(secrets, 'mailchimp', 'Mailchimp', 'Koppeling volgt in een volgende versie', 'Binnenkort', None)

        suite_config = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        suite_config.set_border_width(12)
        tabs.append_page(suite_config, Gtk.Label(label='Suite-koppelingen'))
        self.heading(suite_config, 'Suite Gent — diensten')
        info = Gtk.Label(label='Kies hoe je later gegevens wilt aanleveren. Deze keuzes verbinden de diensten nog niet en bewaren geen wachtwoorden of tokens.', xalign=0)
        info.set_line_wrap(True)
        suite_config.pack_start(info, False, False, 0)
        self.service_choices = {}
        for key, name in (('instagram', 'Instagram'), ('mailchimp', 'Mailchimp'), ('onedrive', 'OneDrive')):
            row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
            row.pack_start(Gtk.Label(label=name, xalign=0), True, True, 0)
            choice = Gtk.ComboBoxText()
            for value, label in (('later', 'Later instellen'), ('manager', 'Via wachtwoordmanager'), ('handmatig', 'Handmatig invullen')):
                choice.append(value, label)
            choice.set_active_id('later')
            row.pack_start(choice, False, False, 0)
            suite_config.pack_start(row, False, False, 0)
            self.service_choices[key] = choice
        note = Gtk.Label(label='Import en export bevatten alleen deze keuzes. De daadwerkelijke aanmelding en veilige opslag van ingevulde gegevens volgen later.', xalign=0)
        note.set_line_wrap(True)
        suite_config.pack_start(note, False, False, 4)
        actions = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        suite_config.pack_start(actions, False, False, 0)
        for label, callback in (('Importeer JSON', self.import_config), ('Exporteer JSON', self.export_config)):
            button = Gtk.Button(label=label)
            button.connect('clicked', callback)
            actions.pack_start(button, False, False, 0)
            self.buttons.append(button)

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
        refresh.connect('clicked', self.handmatig_verversen)
        footer.pack_start(refresh, False, False, 0)
        desktop_button = Gtk.Button(label='Icoon op bureaublad')
        desktop_button.connect('clicked', self.installeer_starter)
        footer.pack_start(desktop_button, False, False, 0)
        self.buttons.append(desktop_button)
        close = Gtk.Button(label='Afsluiten')
        close.connect('clicked', lambda *_: self.on_delete())
        footer.pack_end(close, False, False, 0)
        self.connect('destroy', Gtk.main_quit)
        self.show_all()
        self.progress.hide()
        self.ververs()

    def installeer_starter(self, *_):
        try:
            starter = maak_bureaubladstarter()
        except OSError as exc:
            self.dialog('Icoon maken mislukt', str(exc))
            return
        self.dialog('Icoon gemaakt', 'De snelkoppeling staat op je bureaublad. Mogelijk vraagt Mint bij de eerste keer openen om de starter te vertrouwen.')
        self.status.set_text('Bureaubladstarter gemaakt: ' + str(starter))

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
        self.set_lamp('onepassword', 'ok' if aanwezig('1password') else 'neutral', 'Gevonden' if aanwezig('1password') else 'Niet gevonden')
        self.set_lamp('opcli', 'ok' if aanwezig('op') else 'neutral', 'Gevonden' if aanwezig('op') else 'Niet gevonden')
        self.set_lamp('lastpass', 'ok' if aanwezig('lpass') else 'neutral', 'Gevonden' if aanwezig('lpass') else 'Niet gevonden')
        self.set_lamp('ssh', 'neutral', 'Niet gecontroleerd')
        for key in ('ai','onedrive','mailchimp'):
            self.set_lamp(key, 'neutral', 'Niet gecontroleerd' if key == 'ai' else 'Volgt')
        self.set_lamp('suite', 'ok' if self.suite_dir else 'neutral', 'Map gekozen' if self.suite_dir else 'Niet gekozen')
        self.set_lamp('github', 'neutral', 'Controleren…' if aanwezig('gh') else 'CLI ontbreekt')
        if aanwezig('gh'):
            threading.Thread(target=self.github_status, daemon=True).start()

    def handmatig_verversen(self, *_):
        self.ververs()
        if not self.busy:
            self.status.set_text('Status ververst. De technische details tonen de laatste opdracht.')

    def github_status(self):
        try:
            result = subprocess.run(['gh','auth','status','--active'], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=4)
            found = result.returncode == 0
        except (OSError, subprocess.SubprocessError):
            found = False
        GLib.idle_add(self.set_lamp, 'github', 'ok' if found else 'neutral', 'Aangemeld' if found else 'Niet bevestigd')

    def dialog(self, title, message, question=False):
        dialog = Gtk.MessageDialog(transient_for=self, modal=True,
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
        self.website_btn.set_sensitive(not busy and self.suite_dir is not None)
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
        self.interactief = interactief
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
            if not self.interactief:
                self.details.set_expanded(False)
        else:
            self.status.set_text(self.current + f' niet afgerond (code {code}). Bekijk de technische details.')
            self.details.set_expanded(True)
        self.ververs()

    def install(self, title, script):
        probleem = installatieprobleem()
        if probleem:
            self.dialog('Installatie niet gestart', probleem)
            return
        if not shutil.which('pkexec'):
            self.dialog('Installatie niet gestart', 'PolicyKit (pkexec) is niet beschikbaar.')
            return
        if not self.dialog(title + ' installeren?', 'Je krijgt een grafische vraag om je Mint-wachtwoord. De installatie kan enkele minuten duren.', True): return
        self.start_process(title, ['pkexec','/bin/bash','-euo','pipefail','-c',script])

    def docker_groep(self, *_):
        probleem = installatieprobleem()
        if probleem:
            self.dialog('Instellen niet gestart', probleem)
            return
        if not self.dialog('Docker-toegang instellen?', 'Dit geeft je gebruiker vergaande Docker-rechten in deze VM. Meld je daarna af en opnieuw aan.', True): return
        import pwd
        username = pwd.getpwuid(os.getuid()).pw_name
        self.start_process('Docker-toegang', ['pkexec','/usr/sbin/usermod','-aG','docker',username])

    def install_hermes(self, *_):
        probleem = installatieprobleem()
        if probleem:
            self.dialog('Installatie niet gestart', probleem)
            return
        if not aanwezig('curl'):
            self.dialog('Curl ontbreekt', 'Installeer eerst het basisgereedschap.')
            return
        if self.dialog('Hermes installeren?', 'De officiële installer van Nous Research wordt uitgevoerd. Eventuele vragen verschijnen in Technische details.', True):
            self.start_process('Hermes installeren', ['/bin/bash','-c',HERMES], interactief=True)

    def config_dialog(self, save):
        action = Gtk.FileChooserAction.SAVE if save else Gtk.FileChooserAction.OPEN
        chooser = Gtk.FileChooserDialog(title='Exporteer instellingen' if save else 'Importeer instellingen', transient_for=self, action=action)
        chooser.add_buttons('Annuleren', Gtk.ResponseType.CANCEL, 'Opslaan' if save else 'Openen', Gtk.ResponseType.OK)
        if save:
            chooser.set_do_overwrite_confirmation(True)
            chooser.set_current_name('suite-instellingen.json')
        result = chooser.run()
        filename = chooser.get_filename() if result == Gtk.ResponseType.OK else None
        chooser.destroy()
        return filename

    def export_config(self, *_):
        filename = self.config_dialog(True)
        if not filename: return
        data = {'versie': 1, 'diensten': {key: choice.get_active_id() for key, choice in self.service_choices.items()}}
        try:
            Path(filename).write_text(json.dumps(data, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
        except OSError as exc:
            self.dialog('Export mislukt', str(exc))
            return
        self.status.set_text('Suite-keuzes geëxporteerd zonder geheimen.')

    def import_config(self, *_):
        filename = self.config_dialog(False)
        if not filename: return
        try:
            with open(filename, encoding='utf-8') as file:
                raw = file.read(65537)
            if len(raw) > 65536: raise ValueError('Het bestand is te groot.')
            data = json.loads(raw)
            if not isinstance(data, dict) or set(data) != {'versie', 'diensten'} or type(data['versie']) is not int or data['versie'] != 1:
                raise ValueError('Onbekend formaat of onbekende versie.')
            services = data['diensten']
            if not isinstance(services, dict) or set(services) != set(self.service_choices):
                raise ValueError('De diensten komen niet overeen met dit formaat.')
            if any(not isinstance(value, str) or value not in ('later', 'manager', 'handmatig') for value in services.values()):
                raise ValueError('Ongeldige keuze voor een dienst.')
        except (OSError, UnicodeError, ValueError) as exc:
            self.dialog('Import mislukt', str(exc))
            return
        for key, value in services.items():
            self.service_choices[key].set_active_id(value)
        self.status.set_text('Suite-keuzes geïmporteerd. De diensten zijn nog niet verbonden.')

    def manager_gekozen(self, keuze, label):
        uitleg = {
            '1Password': '1Password: open de app of bekijk de uitleg voor CLI en SSH. Automatisch ophalen volgt later.',
            'Bitwarden': 'Bitwarden: een koppeling wordt voorbereid. Er worden nog geen gegevens opgehaald.',
            'LastPass': 'LastPass: bekijk de CLI-uitleg. Automatisch ophalen en aanmelden vanuit de werkplaats volgen later.',
            'Handmatig / andere manager': 'Handmatige invoer en andere managers worden voorbereid. Er worden nog geen geheimen opgeslagen.'
        }
        label.set_text(uitleg[keuze.get_active_text()])

    def lastpass_uitleg(self, *_):
        if self.dialog('LastPass CLI', 'LastPass heeft een commandoregelprogramma voor Linux. De werkplaats leest er nog geen gegevens uit. Open de documentatie?', True):
            webbrowser.open('https://github.com/LastPass/lastpass-cli')

    def open_onepassword(self, *_):
        executable = shutil.which('1password')
        if not executable:
            self.dialog('1Password niet gevonden', 'Installeer de officiële 1Password-app voor Linux en meld je daarin zelf aan. Je kunt ook een andere wachtwoordmanager gebruiken.')
            return
        try:
            subprocess.Popen([executable], start_new_session=True)
            self.status.set_text('1Password geopend. Meld je aan in de app.')
        except OSError as exc:
            self.dialog('1Password openen mislukt', str(exc))

    def op_uitleg(self, *_):
        if self.dialog('1Password CLI', 'De CLI kan met de 1Password-app samenwerken. De werkplaats leest momenteel nog geen sleutels uit 1Password. Open de officiële installatie-uitleg?', True):
            webbrowser.open('https://developer.1password.com/docs/cli/get-started/')

    def ssh_uitleg(self, *_):
        if self.dialog('SSH met 1Password', 'Stel de SSH-agent in de 1Password-app in en voeg de publieke sleutel zelf toe aan GitHub. Deze werkplaats wijzigt of uploadt geen sleutels. Open de officiële uitleg?', True):
            webbrowser.open('https://developer.1password.com/docs/ssh/agent/')

    def github(self, *_):
        if not aanwezig('gh'):
            self.dialog('GitHub CLI ontbreekt', 'Installeer eerst het basisgereedschap.')
            return
        if self.dialog('GitHub verbinden?', 'De GitHub-aanmelding opent in het onderste paneel en mogelijk in de browser. GitHub CLI kan aanmeldgegevens onversleuteld opslaan als een sleutelring ontbreekt. Dit gebruikt nog geen 1Password-koppeling.', True):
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
        self.website_btn.set_sensitive(True)
        self.set_lamp('suite', 'ok', 'Map gekozen')

    def open_website(self, *_):
        if not self.suite_dir or self.busy:
            return
        if not aanwezig('ddev') or not (self.suite_dir / '.ddev/config.yaml').is_file():
            self.dialog('DDEV niet klaar', 'DDEV of de DDEV-configuratie ontbreekt in deze map.')
            return
        firefox = shutil.which('firefox')
        if not firefox:
            self.dialog('Firefox ontbreekt', 'Installeer Firefox en probeer opnieuw.')
            return
        project = self.suite_dir
        self.set_busy(True)
        self.status.set_text('Lokaal websiteadres controleren…')
        def controleren():
            try:
                url = lokale_ddev_url(project)
                GLib.idle_add(self.website_klaar, firefox, url, None)
            except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as exc:
                GLib.idle_add(self.website_klaar, firefox, None, str(exc))
        threading.Thread(target=controleren, daemon=True).start()

    def website_klaar(self, firefox, url, fout):
        self.set_busy(False)
        if fout:
            self.status.set_text('Lokale website niet geopend.')
            self.dialog('Lokale website niet beschikbaar', fout)
            return False
        try:
            subprocess.Popen([firefox, url], start_new_session=True)
            self.status.set_text('Lokale website geopend in Firefox: ' + url)
        except OSError as exc:
            self.dialog('Firefox openen mislukt', str(exc))
        return False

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
