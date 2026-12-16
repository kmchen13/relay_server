#!/bin/bash
#
# v1.0.1
#
# Met à jour le numéro de version courant des clients (déclenche le forçage
# de mise à jour sur le couple majeur.mineur).
# Format de version attendu : X.Y.Z (ex: 3.9.0)
#
# Usage :
#   updateClientVersion.sh [options] <token> <version>
#
# Options :
#   -h, --help, ?   Affiche cette aide
#   -t              Mode trace : affiche les commandes exécutées (set -x)
#   -o              Option réservée (no-op pour l'instant)
#   -u              Met à jour la version (POST). Sans -u : lit la version (GET)
#   -U, --url URL   URL du relay (défaut: http://localhost:8080)
#
# Exemples :
#   ./updateClientVersion.sh -t -u mon-token 3.9.0
#   ./updateClientVersion.sh mon-token
#   ./updateClientVersion.sh -U https://relay-server-eu.onrender.com -u mon-token 3.9.0
#

set -euo pipefail

# --- Valeurs par défaut ---
RELAY_URL="http://localhost:8080"
TRACE=0
UPDATE=0

# --- Fonction d'aide ---
usage() {
    cat <<EOF
Ce script met à jour le numéro de version courant des clients.
Le forçage de mise à jour se déclenche sur le couple majeur.mineur
(ex: 3.8.x -> 3.9.0 force la mise à jour).

Syntaxe :
    $0 [options] <token> <version>

Options :
    -h, --help, ?   Affiche cette aide
    -t              Mode trace (set -x)
    -o              Option réservée (no-op)
    -u              Met à jour la version (POST). Sans -u : lit la version (GET)
    -U, --url URL   URL du relay (défaut: $RELAY_URL)

Paramètres :
    <token>         Mot de passe admin (Bearer)
    <version>       Version cible au format X.Y.Z (ex: 3.9.0), requis avec -u

Exemples :
    $0 -u mon-token 3.9.0
    $0 mon-token
    $0 -t -u mon-token 3.9.0
    $0 -U https://relay-server-eu.onrender.com -u mon-token 3.9.0
EOF
}

# --- Parsing des options ---
while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help|'?')
            usage
            exit 0
            ;;
        -t)
            TRACE=1
            shift
            ;;
        -o)
            # Option réservée : no-op
            shift
            ;;
        -u)
            UPDATE=1
            shift
            ;;
        -U|--url)
            if [[ $# -lt 2 ]]; then
                echo "❌ -U/--url nécessite une URL" >&2
                exit 1
            fi
            RELAY_URL="$2"
            shift 2
            ;;
        --)
            shift
            break
            ;;
        -*)
            echo "❌ Option inconnue : $1" >&2
            usage >&2
            exit 1
            ;;
        *)
            break
            ;;
    esac
done

# --- Activation du mode trace ---
if [[ "$TRACE" -eq 1 ]]; then
    set -x
fi

# --- Paramètres positionnels ---
TOKEN="${1:-}"
VERSION="${2:-}"

if [[ -z "$TOKEN" ]]; then
    echo "❌ Token manquant" >&2
    usage >&2
    exit 1
fi

# --- Validation de la version (si -u) ---
if [[ "$UPDATE" -eq 1 ]]; then
    if [[ -z "$VERSION" ]]; then
        echo "❌ Version manquante (requise avec -u)" >&2
        usage >&2
        exit 1
    fi
    if ! [[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        echo "❌ Format de version invalide : '$VERSION' (attendu: X.Y.Z)" >&2
        exit 1
    fi
fi

# --- Exécution ---
if [[ "$UPDATE" -eq 1 ]]; then
    echo "📡 POST $RELAY_URL/admin/updateClientVersion (version=$VERSION)"
    curl -sS -w "\nHTTP %{http_code}\n" -X POST \
        "$RELAY_URL/admin/updateClientVersion" \
        -H "Content-Type: application/json" \
        -H "Authorization: Bearer $TOKEN" \
        -d "{\"version\": \"$VERSION\"}"
else
    echo "📡 GET $RELAY_URL/admin/lastClientVersion"
    curl -sS -w "\nHTTP %{http_code}\n" \
        "$RELAY_URL/admin/lastClientVersion" \
        -H "Authorization: Bearer $TOKEN"
fi

echo "✅ Terminé"
exit 0
