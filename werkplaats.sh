#!/usr/bin/env bash
# Business in a Box — experimentele LMDE 7 werkplaats.
set -uo pipefail
APP='Business in a Box'

aanwezig() {
  command -v "$1" >/dev/null 2>&1 || { [ "$1" = hermes ] && [ -x "$HOME/.local/bin/hermes" ]; }
}
lampje() {
  if aanwezig "$1"; then printf '🟢 Gevonden'; else printf '🔴 Niet gevonden'; fi
}
lampje_basis() {
  if aanwezig git && aanwezig curl && aanwezig gh; then printf '🟢 Gevonden'; else printf '🔴 Onvolledig'; fi
}
lampje_dockergroep() {
  if id -nG | tr ' ' '\n' | grep -Fxq docker; then
    printf '🟢 Groep actief'
  else
    printf '🔴 Groep niet actief'
  fi
}
lampje_github() {
  if ! aanwezig gh; then printf '🔴 GitHub CLI ontbreekt'
  elif command -v timeout >/dev/null 2>&1 && timeout 4 gh auth status --active >/dev/null 2>&1; then printf '🟢 Aangemeld'
  else printf '⚪ Aanmelding niet bevestigd'; fi
}
controle() {
  printf 'CONTROLE VAN DE WERKPLAATS\n\n'
  if [ -r /etc/os-release ]; then . /etc/os-release; printf 'Systeem: %s\n' "${PRETTY_NAME:-onbekend}"; fi
  printf 'Gebruiker: %s\n\n' "$(id -un)"
  local item
  for item in git gh docker ddev code hermes; do
    if aanwezig "$item"; then printf '[gevonden] %s\n' "$item"; else printf '[niet gevonden] %s\n' "$item"; fi
  done
  printf '\nEen gevonden opdracht bewijst niet dat de dienst werkt of is verbonden.\n'
}
info() { zenity --info --title="$APP" --width=600 --no-markup --text="$1" || true; }
fout() { zenity --error --title="$APP" --width=600 --no-markup --text="$1" || true; }
vraag() { zenity --question --title="$APP" --width=600 --no-markup --text="$1"; }
vereis() { command -v "$1" >/dev/null 2>&1 || { fout "${2:-$1 is niet gevonden.}"; return 1; }; }
linux_check() {
  if [ ! -r /etc/os-release ]; then fout 'De Linux-versie kan niet worden vastgesteld.'; return 1; fi
  . /etc/os-release
  if [ "${ID:-}" != 'linuxmint' ] || [ "${VERSION_ID:-}" != '7' ] || [[ " ${ID_LIKE:-} " != *' debian '* ]]; then
    fout 'Deze experimentele installatie is gemaakt voor LMDE 7. Op dit systeem voeren we geen installatie uit.'; return 1
  fi
  if [ "$(id -u)" -eq 0 ]; then fout 'Start de utility als gewone gebruiker, niet als root.'; return 1; fi
}
start_installatie() {
  local gekozen="$1" status=0
  linux_check || return 1
  if [ "$gekozen" = 'Hermes' ]; then
    vraag 'Hermes wordt voor deze gebruiker geïnstalleerd via de officiële installer van Nous Research. De installer kan vervolgvragen stellen in de terminal. Doorgaan?' || return 0
    vereis curl 'Installeer eerst de basisgereedschappen.' || return 1
    local installer
    installer=$(mktemp) || return 1
    if ! curl -fsSL https://hermes-agent.nousresearch.com/install.sh -o "$installer"; then rm -f -- "$installer"; fout 'Downloaden van de Hermes-installer is mislukt.'; return 1; fi
    printf '\nHermes wordt geïnstalleerd. Volg eventuele vragen in deze terminal.\n'
    bash "$installer" </dev/tty || status=$?
    rm -f -- "$installer"
  else
    vraag "We installeren: $gekozen. Er kan om je Mint-wachtwoord worden gevraagd in de terminal. Voor Docker, DDEV en VS Code wordt indien nodig een officiële pakketbron toegevoegd. Doorgaan?" || return 0
    printf '\nBevestig eventuele vragen en volg de voortgang in deze terminal.\n'
    sudo -v </dev/tty || { fout 'Geen beheerdersrechten verkregen.'; return 1; }
    case "$gekozen" in
      'Basis: Git, curl en GitHub CLI')
        sudo apt-get update && sudo apt-get install -y git curl ca-certificates gnupg gh || status=$? ;;
      'Docker Engine')
        sudo apt-get update && sudo apt-get install -y ca-certificates curl gnupg &&
        sudo install -m 0755 -d /etc/apt/keyrings &&
        curl -fsSL https://download.docker.com/linux/debian/gpg | sudo tee /etc/apt/keyrings/biab-docker.asc >/dev/null &&
        sudo chmod a+r /etc/apt/keyrings/biab-docker.asc &&
        printf 'Types: deb\nURIs: https://download.docker.com/linux/debian\nSuites: trixie\nComponents: stable\nArchitectures: %s\nSigned-By: /etc/apt/keyrings/biab-docker.asc\n' "$(dpkg --print-architecture)" | sudo tee /etc/apt/sources.list.d/biab-docker.sources >/dev/null &&
        sudo apt-get update && sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin || status=$? ;;
      'DDEV')
        sudo apt-get update && sudo apt-get install -y ca-certificates curl &&
        sudo install -m 0755 -d /etc/apt/keyrings &&
        curl -fsSL https://packages.ddev.com/public/gpg.key | sudo tee /etc/apt/keyrings/biab-ddev.asc >/dev/null &&
        sudo chmod a+r /etc/apt/keyrings/biab-ddev.asc &&
        printf 'Types: deb\nURIs: https://packages.ddev.com/public/deb/ubuntu\nSuites: stable\nComponents: main\nSigned-By: /etc/apt/keyrings/biab-ddev.asc\n' | sudo tee /etc/apt/sources.list.d/biab-ddev.sources >/dev/null &&
        sudo apt-get update && sudo apt-get install -y ddev || status=$? ;;
      'VS Code')
        sudo apt-get update && sudo apt-get install -y ca-certificates curl &&
        sudo install -m 0755 -d /etc/apt/keyrings &&
        curl -fsSL https://packages.microsoft.com/keys/microsoft.asc | sudo tee /etc/apt/keyrings/biab-microsoft.asc >/dev/null &&
        sudo chmod a+r /etc/apt/keyrings/biab-microsoft.asc &&
        printf 'Types: deb\nURIs: https://packages.microsoft.com/repos/code\nSuites: stable\nComponents: main\nArchitectures: %s\nSigned-By: /etc/apt/keyrings/biab-microsoft.asc\n' "$(dpkg --print-architecture)" | sudo tee /etc/apt/sources.list.d/biab-vscode.sources >/dev/null &&
        sudo apt-get update && sudo apt-get install -y code || status=$? ;;
      *) fout 'Onbekend onderdeel.'; return 1 ;;
    esac
  fi
  if [ "$status" -eq 0 ]; then
    info "$gekozen: de installatieopdracht is afgerond. Controleer het resultaat via ‘Werkplaats controleren’. Bij Docker kan extra gebruikersconfiguratie nodig zijn."
  else
    fout "$gekozen is niet volledig geïnstalleerd (code $status). Bekijk de terminal voor de foutmelding."
    return "$status"
  fi
}
installatiemenu() {
  local keuze
  while keuze=$(zenity --list --title='Hulpmiddelen installeren' --text='Groen: gevonden. Rood: ontbreekt. Esc = terug.' --width=700 --height=380 --column='Onderdeel' --column='Status' --print-column=1 \
    'Basis: Git, curl en GitHub CLI' "$(lampje_basis)" \
    'Docker Engine' "$(lampje docker)" \
    'Docker-toegang inschakelen' "$(lampje_dockergroep)" \
    'DDEV' "$(lampje ddev)" 'VS Code' "$(lampje code)" 'Hermes' "$(lampje hermes)" --ok-label='Openen' --cancel-label='Terug'); do
    if [ "$keuze" = 'Docker-toegang inschakelen' ]; then
      linux_check || continue
      vraag 'Dit voegt jouw gebruiker toe aan de docker-groep. Deze groep geeft vergaande rechten op de VM. Daarna moet je je af- en aanmelden. Doorgaan?' || continue
      if sudo usermod -aG docker "$(id -un)" </dev/tty; then info 'Docker-toegang ingesteld. Meld je af en weer aan voordat je verdergaat.'; else fout 'Docker-toegang is niet ingesteld; bekijk de terminal.'; fi
    elif [ -n "$keuze" ]; then
      start_installatie "$keuze" || true
    fi
  done
}
aanmelding() {
  local status=0
  # Externe programma's behandelen hun eigen toetsen. Ctrl+C annuleert ze;
  # de utility blijft open zodat de gebruiker later opnieuw kan beginnen.
  trap ':' INT
  "$@" </dev/tty || status=$?
  trap - INT
  if [ "$status" -eq 130 ]; then
    info 'Aanmelding afgebroken. Je kunt later opnieuw proberen.'
  elif [ "$status" -ne 0 ]; then
    fout 'Aanmelding is niet afgerond; bekijk de terminal. Je kunt later opnieuw proberen.'
  fi
}
accountmenu() {
  local keuze
  while keuze=$(zenity --list --title='Accounts en verbindingen' --text='Esc = terug. Wit: status nog niet bevestigd.' --width=700 --height=350 --column='Onderdeel' --column='Status' --print-column=1 \
    'GitHub en SSH' "$(lampje_github)" \
    'Hermes en AI-dienst' '⚪ Verbinding niet gecontroleerd' \
    'OneDrive' '⚪ Koppeling nog niet beschikbaar' \
    'Mailchimp' '⚪ Koppeling nog niet beschikbaar' --ok-label='Openen' --cancel-label='Terug'); do
    case "$keuze" in
      'GitHub en SSH')
        vereis gh 'Installeer eerst GitHub CLI via Basis.' || continue
        vraag 'GitHub CLI start een aanmelding in de terminal en mogelijk de browser. Esc = terug. Tijdens de terminalstappen kun je afbreken met Ctrl+C. Doorgaan?' || continue
        aanmelding gh auth login --web --git-protocol ssh ;;
      'Hermes en AI-dienst')
        if ! command -v hermes >/dev/null 2>&1 && [ -x "$HOME/.local/bin/hermes" ]; then export PATH="$HOME/.local/bin:$PATH"; fi
        vereis hermes 'Installeer eerst Hermes of open een nieuwe terminal.' || continue
        vraag 'Hermes opent zijn eigen configuratie in de terminal. Esc = terug. Tijdens de terminalstappen kun je afbreken met Ctrl+C. Doorgaan?' || continue
        aanmelding hermes setup ;;
      'OneDrive'|'Mailchimp') info "$keuze: de rechtstreekse koppeling is nog niet gebouwd. We testen die later met een afzonderlijk demo-account." ;;
    esac
  done
}
suitemenu() {
  local map actie
  map=$(zenity --file-selection --directory --title='Kies de lokale Suite-projectmap') || return 0
  [ -f "$map/composer.json" ] || { fout 'Deze map bevat geen composer.json. Kies de lokale Drupal-projectmap.'; return 1; }
  actie=$(zenity --list --title='Suite — lokale werkmap' --text='Esc = terug.' --width=650 --height=300 --column='Actie' \
    'Openen in VS Code' 'Starten met DDEV' 'Terug' --ok-label='Uitvoeren' --cancel-label='Terug') || return 0
  case "$actie" in
    'Openen in VS Code') vereis code 'Installeer eerst VS Code.' && code "$map" ;;
    'Starten met DDEV')
      vereis ddev 'Installeer eerst DDEV.' || return 1
      [ -f "$map/.ddev/config.yaml" ] || { fout 'Deze map heeft nog geen DDEV-configuratie. Er is niets veranderd.'; return 1; }
      vraag "DDEV start het bestaande lokale project in:\n$map\n\nEr worden geen databasegegevens geïmporteerd. Doorgaan?" || return 0
      if (cd "$map" && ddev start </dev/tty); then info 'DDEV is gestart. Controleer de site en de database in de terminal of via ddev describe.'; else fout 'DDEV kon niet starten; bekijk de terminal.'; fi ;;
  esac
}
grafisch_menu() {
  local keuze verslag
  while keuze=$(zenity --list --title="$APP" --width=690 --height=420 \
    --text='Bereid je digitale werkplaats voor. Kies een onderdeel. Esc = afsluiten.' --column='Onderdeel' --column='Status' --print-column=1 \
    'Werkplaats controleren' 'Beschikbaar' 'Hulpmiddelen installeren' 'Proefversie voor LMDE 7' \
    'Accounts verbinden' 'GitHub en Hermes; overige volgen' 'Suite lokaal bewerken' 'Bestaande projectmap' \
    --ok-label='Openen' --cancel-label='Afsluiten'); do
    case "$keuze" in
      'Werkplaats controleren') verslag=$(controle); info "$verslag" ;;
      'Hulpmiddelen installeren') installatiemenu ;;
      'Accounts verbinden') accountmenu ;;
      'Suite lokaal bewerken') suitemenu ;;
    esac
  done
}
case "${1:-}" in
  --check) controle; exit 0 ;;
  --help|-h) printf 'Gebruik: bash werkplaats.sh [--check|--help]\n'; exit 0 ;;
  '') ;;
  *) printf 'Onbekende optie: %s\n' "$1" >&2; exit 2 ;;
esac
if ! command -v zenity >/dev/null 2>&1 || { [ -z "${DISPLAY:-}" ] && [ -z "${WAYLAND_DISPLAY:-}" ]; }; then
  printf 'Een grafische Mint-sessie en Zenity zijn nodig. Installeer eventueel zenity en start het script opnieuw. Gebruik --check voor een tekstcontrole.\n' >&2
  exit 1
fi
grafisch_menu
