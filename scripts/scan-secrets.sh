#!/bin/zsh
# Scans the repo for things that shouldn't be public: emails, home-folder paths, API keys and tokens,
# Google document IDs, webhook URLs and long hex IDs. Exits 1 if anything turns up.
# Addresses on .example domains (reserved for examples) are ignored.
cd "$(dirname "$0")/.."
found=0
scan() {
  local label=$1 pattern=$2
  local hits=$(grep -rInE --exclude-dir=.git --exclude-dir=build --exclude-dir=images --exclude=scan-secrets.sh "$pattern" . \
               | grep -vE '@[A-Za-z0-9.-]+\.example\b|https?://[A-Za-z0-9.-]+\.example\b')
  if [[ -n "$hits" ]]; then
    print -r -- "== $label"
    print -r -- "$hits"
    found=1
  fi
}
scan "email addresses"      '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'
scan "home-folder paths"    '/Users/[A-Za-z0-9._-]+|/home/[A-Za-z0-9._-]+|[A-Z]:\\\\Users\\\\'
scan "API keys and tokens"  'sk-[A-Za-z0-9_-]{20,}|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_|AKIA[0-9A-Z]{16}|xox[abpr]-|AIza[0-9A-Za-z_-]{35}|-----BEGIN [A-Z ]*PRIVATE KEY'
scan "Google Drive/Doc IDs" '/d/[A-Za-z0-9_-]{25,}|[?&]id=[A-Za-z0-9_-]{25,}'
scan "webhook URLs"         'hooks\.slack\.com|discord(app)?\.com/api/webhooks|/webhook/[A-Za-z0-9-]{8,}'
scan "long hex IDs"         '\b[0-9a-fA-F]{32,}\b'
if (( found )); then print "Check the matches above before sharing."; exit 1; fi
print "Clean: no emails, home paths, keys, document IDs, webhooks or long IDs found."
