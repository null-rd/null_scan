#!/bin/bash
# ================================================================
#  null_scan v35.0 — Reconhecimento de Segurança Web
#  Ambiente: Termux (Android, sem root)
#  Uso:      ./null_scan.sh https://site.com.br [--delay 1]
#  Deps:     pkg install curl python openssl coreutils binutils file
# ================================================================

VERMELHO='\033[0;31m'; VERDE='\033[0;32m'; AZUL='\033[0;36m'; AMARELO='\033[1;33m'; ROXO='\033[0;35m'; SEM_COR='\033[0m'
VERSAO="35.0"
UA="Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36"
MAX_URLS=40
MAX_PARAM_TESTES=4
DELAY=0

URL_ORIGINAL=""
while [ $# -gt 0 ]; do
    case "$1" in
        --delay) DELAY="$2"; shift 2 ;;
        *) [ -z "$URL_ORIGINAL" ] && URL_ORIGINAL="$1"; shift ;;
    esac
done

if [ -z "$URL_ORIGINAL" ]; then echo -e "${VERMELHO}[!] Uso: ./null_scan.sh https://site.com.br [--delay 1]${SEM_COR}"; exit 1; fi
command -v curl >/dev/null 2>&1 || { echo -e "${VERMELHO}[!] curl não encontrado. Rode: pkg install curl${SEM_COR}"; exit 1; }

case "$URL_ORIGINAL" in http://*|https://*) ;; *) URL_ORIGINAL="https://$URL_ORIGINAL" ;; esac
SCHEME=$(echo "$URL_ORIGINAL" | sed 's|://.*||')
TARGET=$(echo "$URL_ORIGINAL" | sed -e 's|^[^/]*//||' -e 's|/.*$||')
[ -z "$TARGET" ] && { echo -e "${VERMELHO}[!] URL inválida.${SEM_COR}"; exit 1; }
BASE_URL="${SCHEME}://${TARGET}"
REPORT="relatorio_v35_${TARGET}.html"
REPORT_JSON="relatorio_v35_${TARGET}.json"
REPORT_MD="relatorio_v35_${TARGET}.md"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

cget() { [ "$DELAY" != "0" ] && sleep "$DELAY"; curl -sS --connect-timeout 8 --max-time 25 --max-redirs 5 --compressed --proto =http,=https -A "$UA" "$@" 2>/dev/null; }
cget_status() { cget -o /dev/null -w '%{http_code}' "$1"; }
cget_time()   { cget -o /dev/null -w '%{time_total}' "$1"; }
html_escape() { local s=$1; s=${s//&/&amp;}; s=${s//</&lt;}; s=${s//>/&gt;}; printf '%s' "$s"; }
json_escape() { local s=$1; s=${s//\\/\\\\}; s=${s//\"/\\\"}; s=${s//$'\n'/\\n}; s=${s//$'\r'/}; printf '%s' "$s"; }
first_param() { printf '%s' "$1" | awk -F'[?&]' '{for(i=2;i<=NF;i++){split($i,a,"="); if(a[1]!=""){print a[1]; exit}}}'; }
make_payload() { local rep=$(printf '%s' "$3" | sed 's/[&]/\\&/g'); printf '%s' "$1" | sed "s|\(${2}=[^&]*\)|${2}=${rep}|"; }

resolve_ip() {
    local ip=""
    if command -v python3 >/dev/null 2>&1; then ip=$(python3 -c "import socket;print(socket.gethostbyname('$TARGET'))" 2>/dev/null | head -n1); fi
    if [ -z "$ip" ] && command -v getent >/dev/null 2>&1; then ip=$(getent hosts "$TARGET" 2>/dev/null | awk '{print $1}' | head -n1); fi
    if [ -z "$ip" ] && command -v nslookup >/dev/null 2>&1; then ip=$(nslookup "$TARGET" 2>/dev/null | awk '/^Address: /{print $2}' | tail -n1); fi
    if [ -z "$ip" ] && command -v host >/dev/null 2>&1; then ip=$(host "$TARGET" 2>/dev/null | grep -oE '([0-9]{1,3}\.){3}[0-9]{1,3}' | tail -n1); fi
    [ -z "$ip" ] && ip=$(cget -o /dev/null -w '%{remote_ip}' "$URL_ORIGINAL")
    echo "${ip:-Indisponível}"
}

QTD_CRITICA=0; QTD_ALTA=0; QTD_MEDIA=0; QTD_BAIXA=0
SCORE_PENALIDADE=0
HTML_FALHAS=""; HTML_TESTES=""; HTML_DIRS=""; HTML_SITES=""; HTML_CONTEUDO=""
JSON_FALHAS=""
MD_FALHAS=""

add_falha() {
    local SEV="$1" TITULO="$2" IMPACTO="$3" PROVA="$4" FIX="$5" CAT="${6:-Geral}"
    case "$SEV" in
        CRITICA) QTD_CRITICA=$((QTD_CRITICA+1)); SEV_CLS="sev-critica"; LABEL="CRÍTICA"; SCORE_PENALIDADE=$((SCORE_PENALIDADE+15)) ;;
        ALTA)    QTD_ALTA=$((QTD_ALTA+1)); SEV_CLS="sev-alta"; LABEL="ALTA"; SCORE_PENALIDADE=$((SCORE_PENALIDADE+10)) ;;
        MEDIA)   QTD_MEDIA=$((QTD_MEDIA+1)); SEV_CLS="sev-media"; LABEL="MÉDIA"; SCORE_PENALIDADE=$((SCORE_PENALIDADE+5)) ;;
        *)       QTD_BAIXA=$((QTD_BAIXA+1)); SEV_CLS="sev-baixa"; LABEL="BAIXA"; SCORE_PENALIDADE=$((SCORE_PENALIDADE+2)) ;;
    esac
    HTML_FALHAS+="<div class='falha'><span class='badge $SEV_CLS'>$LABEL</span> <small style='color:#8b949e;'>[$CAT]</small><h3>$(html_escape "$TITULO")</h3><div class='impacto'><strong>Impacto:</strong> $(html_escape "$IMPACTO")</div><div class='prova'><strong>Prova:</strong><br>$(html_escape "$PROVA")</div><div class='fix'><strong>Como corrigir:</strong> $(html_escape "$FIX")</div></div>"
    HTML_TESTES+="<li><b style='color: #f85149;'>[VULNERÁVEL]</b> $(html_escape "$TITULO")</li>"
    JSON_FALHAS+="{\"severidade\":\"$LABEL\",\"categoria\":\"$(json_escape "$CAT")\",\"titulo\":\"$(json_escape "$TITULO")\",\"impacto\":\"$(json_escape "$IMPACTO")\",\"prova\":\"$(json_escape "$PROVA")\",\"fix\":\"$(json_escape "$FIX")\"},"
    MD_FALHAS+=$'\n'"- **[$LABEL] ($CAT) $TITULO** — $IMPACTO"$'\n'"  - Prova: \`$(echo "$PROVA" | tr '\n' ' ')\`"$'\n'
}
add_seguro() { HTML_TESTES+="<li><b style='color: #3fb950;'>[SEGURO]</b> $(html_escape "$1")</li>"; }

clear
echo -e "${AZUL}====================================================${SEM_COR}"
echo -e "${VERDE}     null_scan v$VERSAO (Termux Edition)            ${SEM_COR}"
echo -e "${AZUL}====================================================${SEM_COR}"
echo -e "${AMARELO}[*] Alvo: $URL_ORIGINAL (delay=${DELAY}s)${SEM_COR}\n"

IP=$(resolve_ip)
echo -e "${ROXO}[+] IP resolvido: $IP${SEM_COR}"

META=$(cget -D "$TMP/headers.txt" -o "$TMP/body.html" -w '%{http_code} %{time_total} %{size_download}' "$URL_ORIGINAL")
CODE_MAIN=$(echo "$META" | awk '{print $1}')
T_BASELINE=$(echo "$META" | awk '{print $2}')
SIZE_MAIN=$(echo "$META" | awk '{print $3}')
if [ -z "$CODE_MAIN" ] || [ "$CODE_MAIN" = "000" ]; then echo -e "${VERMELHO}[!] Falha de conexão.${SEM_COR}"; exit 1; fi
echo -e "${ROXO}[+] Homepage: HTTP $CODE_MAIN em ${T_BASELINE}s (size=${SIZE_MAIN})${SEM_COR}\n"

FAKE_GLOBAL="nsc_global_fake_${RANDOM}.txt"
FAKE_META=$(cget -o "$TMP/fake_global_body" -w '%{http_code} %{size_download} %{content_type}' "${BASE_URL}/${FAKE_GLOBAL}")
FAKE_CODE=$(echo "$FAKE_META" | awk '{print $1}')
FAKE_SIZE=$(echo "$FAKE_META" | awk '{print $2}')
FAKE_CT=$(echo "$FAKE_META" | awk '{print $3}')
echo -e "${ROXO}[*] Baseline global Soft404: HTTP $FAKE_CODE size=${FAKE_SIZE:-0} type=${FAKE_CT:-?}${SEM_COR}"

HEADERS_RAW=$(tr -d '\r' < "$TMP/headers.txt")
BODY=$(cat "$TMP/body.html")
SERVER=$(echo "$HEADERS_RAW" | grep -i '^Server:' | head -n1 | sed 's/^[Ss]erver: *//')
XPOWERED=$(echo "$HEADERS_RAW" | grep -i '^X-Powered-By:' | head -n1 | sed 's/^[Xx]-[Pp]owered-[Bb]y: *//')

CMS="Desconhecida"
echo "$BODY" | grep -qi "wp-content\|wp-includes" && CMS="WordPress"
[ "$CMS" = "Desconhecida" ] && echo "$BODY" | grep -qi "joomla" && CMS="Joomla"
[ "$CMS" = "Desconhecida" ] && echo "$BODY" | grep -qi "drupal" && CMS="Drupal"
[ "$CMS" = "Desconhecida" ] && echo "$BODY" | grep -qi "cdn.shopify.com" && CMS="Shopify"
[ "$CMS" = "Desconhecida" ] && echo "$BODY" | grep -qi "route=product\|catalog/view" && CMS="OpenCart"

VQMOD_DETECT=0
for P in "vqmod/" "vqmod/xml/" "vqmod/vqcache/" "vqmod/logs/error.log" "index.php?route=common/home" "catalog/view/theme/default/template/common/home.tpl"; do
    C=$(cget_status "${BASE_URL}/$P")
    case "$P" in
        vqmod/*) if [ "$C" = "200" ] || [ "$C" = "403" ]; then VQMOD_DETECT=1; fi ;;
        index.php?route=*) if [ "$C" = "200" ]; then CMS="OpenCart"; fi ;;
    esac
done
if [ "$VQMOD_DETECT" -eq 1 ] && [ "$CMS" = "OpenCart" ]; then
    add_falha "MEDIA" "vQmod detectado (OpenCart)" "Sistema de modificações XML; caminhos internos existem (ex: /vqmod/)" "Detectado diretório/rotas vQmod" "Restrinja acesso ao diretório vqmod/ no Apache." "Fingerprint"
fi

STACK=""
echo "$HEADERS_RAW" | grep -qi "PHPSESSID" && STACK="${STACK:+$STACK + }PHP"
echo "$HEADERS_RAW" | grep -qi "JSESSIONID" && STACK="${STACK:+$STACK + }Java"
echo "$HEADERS_RAW" | grep -qi "connect.sid" && STACK="${STACK:+$STACK + }Node.js/Express"
echo "$HEADERS_RAW" | grep -qi "laravel_session" && STACK="${STACK:+$STACK + }Laravel"
echo "$HEADERS_RAW" | grep -qi "ASP.NET_SessionId" && STACK="${STACK:+$STACK + }ASP.NET"
echo "$HEADERS_RAW" | grep -qi "cf-ray" && STACK="${STACK:+$STACK + }Cloudflare"
[ -z "$STACK" ] && STACK="Não identificada"

if echo "$XPOWERED" | grep -qiE 'PHP/(5\.|7\.[0-4])'; then
    add_falha "MEDIA" "PHP em fim de vida (EOL)" "Sem patches de segurança oficiais (PHP 7.4 EOL desde 2022)." "X-Powered-By: $XPOWERED" "Atualize para PHP 8.2+." "CVE Contexto"
fi
if echo "$SERVER" | grep -qiE 'Apache/(2\.[0-2]\.|2\.4\.[0-3][0-9])'; then
    add_falha "MEDIA" "Apache em versão antiga" "Pode conter CVEs conhecidas de 2.4.x." "Server: $SERVER" "Atualize Apache para 2.4.60+." "CVE Contexto"
fi
if echo "$SERVER" | grep -qiE 'OpenSSL/(1\.0|1\.1\.[0-1])'; then
    add_falha "ALTA" "OpenSSL antigo" "CVEs conhecidas (Heartbleed, etc.)." "Server: $SERVER" "Atualize OpenSSL." "CVE Contexto"
fi

echo -e "\n${AZUL}[1/11] Headers de segurança e Cookies...${SEM_COR}"
if ! echo "$HEADERS_RAW" | grep -qi "Content-Security-Policy"; then add_falha "MEDIA" "CSP Ausente" "Facilita ataques XSS." "$(html_escape "$(echo "$HEADERS_RAW" | head -n 6)")" "Adicione Content-Security-Policy." "Hardening"; else add_seguro "CSP presente"; fi
if ! echo "$HEADERS_RAW" | grep -qi "X-Frame-Options"; then add_falha "MEDIA" "X-Frame-Options Ausente" "Clickjacking." "Headers sem X-Frame-Options" "Adicione X-Frame-Options: SAMEORIGIN." "Hardening"; else add_seguro "X-Frame-Options presente"; fi
if ! echo "$HEADERS_RAW" | grep -qi "X-Content-Type-Options: *nosniff"; then add_falha "BAIXA" "X-Content-Type-Options Ausente" "MIME sniffing." "Header ausente" "Adicione nosniff." "Hardening"; else add_seguro "X-Content-Type-Options presente"; fi
if ! echo "$HEADERS_RAW" | grep -qi "Strict-Transport-Security"; then if [ "$SCHEME" = "https" ]; then add_falha "MEDIA" "HSTS Ausente" "MITM." "Header ausente" "Adicione HSTS." "Hardening"; fi; else add_seguro "HSTS presente"; fi
if ! echo "$HEADERS_RAW" | grep -qi "Referrer-Policy"; then add_falha "BAIXA" "Referrer-Policy Ausente" "Vazamento de URL." "Header ausente" "Adicione Referrer-Policy." "Hardening"; else add_seguro "Referrer-Policy presente"; fi
if ! echo "$HEADERS_RAW" | grep -qi "Permissions-Policy"; then add_falha "BAIXA" "Permissions-Policy Ausente" "Sem controle de features." "Header ausente" "Adicione Permissions-Policy." "Hardening"; else add_seguro "Permissions-Policy presente"; fi

COOKIE_LINES=$(echo "$HEADERS_RAW" | grep -i '^Set-Cookie:')
if [ -n "$COOKIE_LINES" ]; then
    SESS_RE='PHPSESSID|JSESSIONID|laravel_session|ASP\.NET_SessionId|connect\.sid'
    CK_SESS=$(echo "$COOKIE_LINES" | grep -iE "$SESS_RE")
    CK_PREF=$(echo "$COOKIE_LINES" | grep -viE "$SESS_RE")
    if [ -n "$CK_SESS" ]; then
        CK_NOHO_S=$(echo "$CK_SESS" | grep -vi "HttpOnly")
        if [ -n "$CK_NOHO_S" ]; then add_falha "ALTA" "Cookie de sessão sem HttpOnly" "Roubo de sessão via XSS." "$(html_escape "$CK_NOHO_S")" "Adicione HttpOnly ao cookie de sessão." "Cookies"; else add_seguro "Cookies de sessão com HttpOnly"; fi
        CK_NOSEC_S=$(echo "$CK_SESS" | grep -vi "Secure")
        if [ "$SCHEME" = "https" ] && [ -n "$CK_NOSEC_S" ]; then add_falha "MEDIA" "Cookie de sessão sem Secure" "Cookie trafega em HTTP." "$(html_escape "$CK_NOSEC_S")" "Adicione Secure ao cookie de sessão." "Cookies"; fi
    else add_seguro "Cookies de sessão (nenhum detectado)"; fi
    if [ -n "$CK_PREF" ]; then
        CK_NOHO_P=$(echo "$CK_PREF" | grep -vi "HttpOnly")
        if [ -n "$CK_NOHO_P" ]; then add_falha "BAIXA" "Cookies de preferência sem HttpOnly" "Risco baixo." "$(html_escape "$CK_NOHO_P")" "Adicione HttpOnly se possível." "Cookies"; fi
        CK_NOSEC_P=$(echo "$CK_PREF" | grep -vi "Secure")
        if [ "$SCHEME" = "https" ] && [ -n "$CK_NOSEC_P" ]; then add_falha "BAIXA" "Cookies de preferência sem Secure" "Risco baixo." "$(html_escape "$CK_NOSEC_P")" "Adicione Secure se possível." "Cookies"; fi
    fi
else add_seguro "Cookies (nenhum emitido)"; fi

echo -e "\n${AZUL}[2/11] TLS/SSL...${SEM_COR}"
CERT_INFO="N/A (HTTP)"
if [ "$SCHEME" = "https" ]; then
    if command -v openssl >/dev/null 2>&1; then
        CERT_END=$(echo | openssl s_client -connect "${TARGET}:443" -servername "$TARGET" 2>/dev/null | openssl x509 -noout -enddate 2>/dev/null | cut -d= -f2-)
        if [ -n "$CERT_END" ]; then
            END_EPOCH=$(date -d "$CERT_END" +%s 2>/dev/null)
            if [ -n "$END_EPOCH" ]; then
                DAYS_LEFT=$(( (END_EPOCH - $(date +%s)) / 86400 ))
                CERT_INFO="$CERT_END ($DAYS_LEFT dias)"
                if [ "$DAYS_LEFT" -le 0 ]; then
                    add_falha "ALTA" "Certificado expirado" "MITM." "notAfter: $CERT_END" "Renove." "TLS"
                elif [ "$DAYS_LEFT" -le 15 ]; then
                    add_falha "MEDIA" "Certificado expira em breve" "Risco de queda." "notAfter: $CERT_END" "Renove." "TLS"
                else
                    add_seguro "Certificado válido ($DAYS_LEFT dias)"
                fi
            fi
        fi
    else
        CERT_INFO="Não verificado (openssl ausente)"
        add_seguro "Certificado (openssl ausente)"
    fi
    META_HTTP=$(cget -o /dev/null -w '%{http_code} %{redirect_url}' "http://$TARGET/")
    C_HTTP=$(echo "$META_HTTP" | awk '{print $1}')
    R_HTTP=$(echo "$META_HTTP" | awk '{print $2}')
    case "$C_HTTP" in
        301|302|307|308)
            case "$R_HTTP" in
                https://*) add_seguro "HTTP→HTTPS" ;;
                *) add_falha "BAIXA" "Redirect HTTP inesperado" "Pode levar a site externo." "HTTP → $C_HTTP → ${R_HTTP:-}" "Ajuste 301 para HTTPS." "TLS" ;;
            esac
            ;;
        000) add_seguro "HTTP não responde" ;;
        *) add_falha "BAIXA" "HTTP sem redirect" "Usuário em HTTP puro." "http://$TARGET/ → $C_HTTP" "Ative 301 e HSTS." "TLS" ;;
    esac
else
    add_falha "ALTA" "Site sem HTTPS" "Dados em texto puro." "Alvo usa http" "Migre para HTTPS." "TLS"
fi

echo -e "\n${AZUL}[3/11] Métodos, CORS, Host e Redirect...${SEM_COR}"
OPTIONS_RAW=$(cget -X OPTIONS -D - -o /dev/null "$URL_ORIGINAL")
ALLOW=$(echo "$OPTIONS_RAW" | tr -d '\r' | grep -i '^Allow:' | head -n1 | sed 's/^[Aa]llow: *//')
if echo "$ALLOW" | grep -qi "TRACE"; then add_falha "MEDIA" "TRACE habilitado" "XST." "Allow: $ALLOW" "Desabilite TRACE." "HTTP"; else add_seguro "TRACE ausente"; fi
if echo "$ALLOW" | grep -qi "PUT"; then add_falha "BAIXA" "PUT habilitado" "Sobrescrever arquivos." "Allow: $ALLOW" "Restrinja métodos." "HTTP"; fi
if echo "$ALLOW" | grep -qi "DELETE"; then add_falha "BAIXA" "DELETE habilitado" "Excluir recursos." "Allow: $ALLOW" "Restrinja métodos." "HTTP"; fi

CORS_HDRS=$(cget -D - -o /dev/null -H "Origin: https://evil.com" "$URL_ORIGINAL")
ACAO=$(echo "$CORS_HDRS" | tr -d '\r' | grep -i '^Access-Control-Allow-Origin:' | head -n1)
if echo "$ACAO" | grep -qi "evil.com"; then add_falha "MEDIA" "CORS reflete origem" "Leitura de API." "$(html_escape "$ACAO")" "Valide origem." "CORS"; else add_seguro "CORS restrito"; fi

HOST_RESP=$(cget -H "Host: nullscan-evil.example" "$URL_ORIGINAL")
HOST_CRIT=$(echo "$HOST_RESP" | grep -oE '(href|src|action)="[^"]*nullscan-evil[^"]*"' | head -n3)
HOST_LOC=$(curl -sS --connect-timeout 5 --max-time 10 -A "$UA" -D - -o /dev/null --max-redirs 0 -H "Host: nullscan-evil.example" "$URL_ORIGINAL" 2>/dev/null | tr -d '\r' | grep -i '^Location:.*nullscan-evil')
if [ -n "$HOST_CRIT" ] || [ -n "$HOST_LOC" ]; then
    add_falha "MEDIA" "Host Header Injection" "Cache poisoning / Link injection." "Refletido em: $HOST_CRIT $HOST_LOC" "Valide Host no vhost." "Host"
else add_seguro "Host Header não refletido em locais críticos"; fi

OR_FOUND=""
for P in "url" "redirect" "next" "return" "redir" "r" "dest" "destination"; do
    RESP=$(curl -sS --connect-timeout 5 --max-time 10 -A "$UA" -D - -o /dev/null --max-redirs 0 "${URL_ORIGINAL}?${P}=https://evil.com" 2>/dev/null | tr -d '\r')
    CODE=$(echo "$RESP" | head -n1 | awk '{print $2}')
    LOC=$(echo "$RESP" | grep -i '^Location:' | head -n1 | sed 's/^[Ll]ocation: *//')
    case "$CODE" in
        301|302|303|307|308)
            case "$LOC" in
                https://evil.com*|http://evil.com*|//evil.com*) OR_FOUND="$P"; break ;;
            esac
            ;;
    esac
done
if [ -n "$OR_FOUND" ]; then add_falha "MEDIA" "Open Redirect (?$OR_FOUND)" "Phishing." "GET ?$OR_FOUND=evil.com → Location para domínio externo" "Valide destino." "Redirect"; else add_seguro "Open Redirect"; fi

echo -e "\n${AZUL}[4/11] Crawler + robots/sitemap...${SEM_COR}"
URLS_RAW="$TMP/urls_raw.txt"
: > "$URLS_RAW"

add_site_url() {
    u="$1"
    [ -z "$u" ] && return 0
    u=$(echo "$u" | tr -d "
" | sed "s/^[[:space:]]*//;s/[[:space:]]*$//;s/ /%20/g")
    case "$u" in
        mailto:*|javascript:*|tel:*|data:*|"#"*) return 0 ;;
    esac
    u="${u%%#*}"
    case "$u" in
        //*) u="${SCHEME}:$u" ;;
        /*) u="${BASE_URL}$u" ;;
    esac
    hp=$(echo "$u" | sed -e "s|^[^/]*//||" -e "s|/.*$||")
    [ "$hp" = "$TARGET" ] && echo "$u" >> "$URLS_RAW"
    return 0
}

SMAP=$(cget "${BASE_URL}/sitemap.xml")
echo "$SMAP" | grep -o '<loc>[^<]*' | sed 's/^<loc>//;s/^[[:space:]]*//' > "$TMP/smap_urls.txt"
while read -r U; do add_site_url "$U"; done < "$TMP/smap_urls.txt"

echo "$BODY" | grep -o 'href="[^"]*"' | sed -e 's/^href="//' -e 's/"$//' > "$TMP/href_urls.txt"
while read -r L; do add_site_url "$L"; done < "$TMP/href_urls.txt"

ROBOTS=$(cget "${BASE_URL}/robots.txt")
echo "$ROBOTS" | grep -i '^Disallow:' | sed 's/^[Dd]isallow: *//' > "$TMP/robots_urls.txt"
while read -r P; do [ -n "$P" ] && add_site_url "${BASE_URL}${P%/}"; done < "$TMP/robots_urls.txt"

sort -u "$URLS_RAW" | grep -v "^${BASE_URL}$" | head -n "$MAX_URLS" > "$TMP/urls_final.txt"
N_TOTAL=$(wc -l < "$TMP/urls_final.txt")
PARAM_URLS="$TMP/urls_param.txt"
: > "$PARAM_URLS"
i=0
while read -r U; do
    i=$((i+1))
    META=$(cget -o "$TMP/page_$i.html" -w '%{http_code} %{size_download}' "$U")
    CODE=$(echo "$META" | awk '{print $1}')
    SZ=$(echo "$META" | awk '{print $2}')
    case "$U" in
        */)
            if [ "$CODE" = "200" ] && grep -qi "Index of" "$TMP/page_$i.html" 2>/dev/null; then
                add_falha "MEDIA" "Directory Listing ($U)" "Listagem de arquivos." "HTTP 200 com 'Index of'" "Desabilite autoindex." "Crawler"
            fi
            ;;
    esac
    if [ "$CODE" = "$FAKE_CODE" ] && [ "$SZ" -le $((FAKE_SIZE + 50)) ]; then
        HTML_SITES+="<li><b>$(html_escape "$U")</b> → HTTP $CODE (provável Soft404)</li>"
    else
        HTML_SITES+="<li><b>$(html_escape "$U")</b> → HTTP $CODE</li>"
    fi
    if echo "$U" | grep -q '?'; then echo "$U" >> "$PARAM_URLS"; fi
done < "$TMP/urls_final.txt"
[ -n "$HTML_SITES" ] || HTML_SITES="<li>Nenhuma URL mapeada.</li>"

echo -e "\n${AZUL}[5/11] Injeções (SQLi multi-DBMS, XSS, LFI)...${SEM_COR}"
SQLI_FOUND=0
head -n "$MAX_PARAM_TESTES" "$PARAM_URLS" > "$TMP/sqli_cand.txt"
if [ ! -s "$TMP/sqli_cand.txt" ]; then
    case "$URL_ORIGINAL" in
        *\?*) echo "${URL_ORIGINAL}&id=" >> "$TMP/sqli_cand.txt"; echo "${URL_ORIGINAL}&q=" >> "$TMP/sqli_cand.txt" ;;
        *)    echo "${URL_ORIGINAL}?id=" >> "$TMP/sqli_cand.txt"; echo "${URL_ORIGINAL}?q=" >> "$TMP/sqli_cand.txt" ;;
    esac
fi

sqli_test() {
    U="$1"
    P="$2"
    TB=$(cget_time "$U")
    UE=$(make_payload "$U" "$P" "1%27")
    EBODY=$(cget "$UE")
    if echo "$EBODY" | grep -qiE "sql syntax|mysql_fetch|valid MySQL input|warning.*mysql|PostgreSQL|psql|SQLite|ORA-[0-9]+|Microsoft SQL|Unclosed quotation mark|syntax error near|unexpected token"; then
        SQLI_SEV="CRITICA"
        SQLI_MSG="SQL Injection (erros do banco)"
        SQLI_PROOF="$U → $UE"
        return 0
    fi
    TT=$(cget_time "$(make_payload "$U" "$P" "1%27+AND+SLEEP(5)--+")")
    DIFF=$(awk -v a="$TT" -v b="$TB" 'BEGIN{d=a-b; if(d<0)d=-d; printf "%.1f", d}')
    if awk -v d="$DIFF" 'BEGIN{exit !(d>=3.0)}'; then
        SQLI_SEV="ALTA"
        SQLI_MSG="SQL Injection (time-based MySQL)"
        SQLI_PROOF="Normal: ${TB}s | SLEEP(5): ${TT}s | Dif: ${DIFF}s"
        return 0
    fi
    TT=$(cget_time "$(make_payload "$U" "$P" "1%27%3BSELECT+pg_sleep(5)--+")")
    DIFF=$(awk -v a="$TT" -v b="$TB" 'BEGIN{d=a-b; if(d<0)d=-d; printf "%.1f", d}')
    if awk -v d="$DIFF" 'BEGIN{exit !(d>=3.0)}'; then
        SQLI_SEV="ALTA"
        SQLI_MSG="SQL Injection (time-based PostgreSQL)"
        SQLI_PROOF="Normal: ${TB}s | pg_sleep(5): ${TT}s | Dif: ${DIFF}s"
        return 0
    fi
    TT=$(cget_time "$(make_payload "$U" "$P" "1%27%3BWAITFOR+DELAY+%270:0:5%27--+")")
    DIFF=$(awk -v a="$TT" -v b="$TB" 'BEGIN{d=a-b; if(d<0)d=-d; printf "%.1f", d}')
    if awk -v d="$DIFF" 'BEGIN{exit !(d>=3.0)}'; then
        SQLI_SEV="ALTA"
        SQLI_MSG="SQL Injection (time-based MSSQL)"
        SQLI_PROOF="Normal: ${TB}s | WAITFOR 5: ${TT}s | Dif: ${DIFF}s"
        return 0
    fi
    BT=$(make_payload "$U" "$P" "1%27+AND+%271%27=%271")
    BF=$(make_payload "$U" "$P" "1%27+AND+%271%27=%272")
    L1=$(cget -o /dev/null -w '%{size_download}' "$BT")
    L2=$(cget -o /dev/null -w '%{size_download}' "$BF")
    if [ "$L1" -gt "$L2" ]; then DIFF=$((L1-L2)); else DIFF=$((L2-L1)); fi
    REF=$((L1/5))
    [ "$REF" -lt 100 ] && REF=100
    if [ "$DIFF" -gt "$REF" ]; then
        SQLI_SEV="ALTA"
        SQLI_MSG="SQL Injection (boolean-based)"
        SQLI_PROOF="True: $L1 bytes | False: $L2 bytes | Dif: $DIFF bytes"
        return 0
    fi
    return 1
}

while read -r CU; do
    [ -z "$CU" ] && continue
    P=$(first_param "$CU")
    [ -z "$P" ] && continue
    SQLI_SEV=""
    SQLI_MSG=""
    SQLI_PROOF=""
    if sqli_test "$CU" "$P"; then
        add_falha "$SQLI_SEV" "$SQLI_MSG" "Leitura/alteração do banco." "$(html_escape "$SQLI_PROOF")" "Use Prepared Statements." "Injection"
        SQLI_FOUND=1
        break
    fi
done < "$TMP/sqli_cand.txt"
[ "$SQLI_FOUND" -eq 1 ] || add_seguro "SQL Injection"

XSS_FOUND=0
XSS_MARKER="nsc${RANDOM}x"
XSS_PAYLOADS=("><svg/onload=alert('$XSS_MARKER')>" "'><img src=x onerror=alert('$XSS_MARKER')>")
if curl -sS --connect-timeout 8 --max-time 20 -A "$UA" "${URL_ORIGINAL}<script>alert(1)</script>" 2>/dev/null | grep -q "<script>alert(1)</script>"; then
    add_falha "ALTA" "XSS Refletido (path)" "Execução de script." "GET ${URL_ORIGINAL}<script>alert(1)</script>" "Escape a saída." "XSS"
    XSS_FOUND=1
fi
if [ "$XSS_FOUND" -eq 0 ]; then
    XSS_CAND="$TMP/xss_cand.txt"
    head -n 3 "$PARAM_URLS" > "$XSS_CAND"
    if [ ! -s "$XSS_CAND" ]; then
        case "$URL_ORIGINAL" in
            *\?*) echo "${URL_ORIGINAL}&q=" >> "$XSS_CAND" ;;
            *)    echo "${URL_ORIGINAL}?q=" >> "$XSS_CAND" ;;
        esac
    fi
    while read -r XU; do
        [ -z "$XU" ] && continue
        P=$(first_param "$XU")
        [ -z "$P" ] && continue
        for PAY in "${XSS_PAYLOADS[@]}"; do
            XU2=$(make_payload "$XU" "$P" "$PAY")
            XSS_BODY=$(cget "$XU2")
            if echo "$XSS_BODY" | grep -qF "$PAY"; then
                add_falha "ALTA" "XSS Refletido ($P)" "Execução de script." "GET $XU2 → payload refletido sem escape ($PAY)" "Sanitize a entrada com htmlspecialchars()." "XSS"
                XSS_FOUND=1
                break 2
            fi
        done
    done < "$XSS_CAND"
    [ "$XSS_FOUND" -eq 1 ] || add_seguro "XSS Refletido"
fi

CI_PROOF=""
if cget "${URL_ORIGINAL};id" | grep -q "uid="; then
    CI_PROOF="${URL_ORIGINAL};id"
elif cget "${URL_ORIGINAL}|id" | grep -q "uid="; then
    CI_PROOF="${URL_ORIGINAL}|id"
fi
if [ -n "$CI_PROOF" ]; then
    add_falha "CRITICA" "Command Injection (RCE)" "Execução de comandos." "$(html_escape "$CI_PROOF")" "Nunca use system()/exec()." "Injection"
else
    add_seguro "Command Injection"
fi

LFI_FOUND=""
for LP in "page" "file" "template"; do
    case "$URL_ORIGINAL" in
        *\?*) LURL="${URL_ORIGINAL}&${LP}=../../../../etc/passwd" ;;
        *)    LURL="${URL_ORIGINAL}?${LP}=../../../../etc/passwd" ;;
    esac
    if cget "$LURL" | grep -q "root:x:0:0"; then
        LFI_FOUND="$LURL"
        break
    fi
    LURL2="${URL_ORIGINAL}?${LP}=php://filter/convert.base64-encode/resource=index.php"
    if cget "$LURL2" | grep -qE '^[A-Za-z0-9+/=]{20,}'; then
        LFI_FOUND="$LURL2 (php://filter)"
        break
    fi
done
if [ -n "$LFI_FOUND" ]; then
    add_falha "ALTA" "LFI" "Leitura de arquivos." "$(html_escape "$LFI_FOUND")" "Use whitelist." "Injection"
else
    add_seguro "LFI"
fi

echo -e "\n${AZUL}[6/11] Arquivos sensíveis (baseline + .DS_Store)...${SEM_COR}"
FILES=(".env" ".git/config" ".git/HEAD" ".svn/entries" ".htaccess" ".htpasswd" "wp-config.php" "wp-config.php.bak" "config.php" "backup.sql" "dump.sql" "db.sql" "backup.zip" "site.zip" ".DS_Store" "crossdomain.xml" "web.config" "server-status" "server-info" "phpinfo.php" "info.php" "test.php" "error_log" "composer.json" "package.json")
i=0
for F in "${FILES[@]}"; do
    i=$((i+1))
    ( cget -o "$TMP/filebody_$i" -w '%{http_code} %{size_download} %{content_type}' "${BASE_URL}/$F" > "$TMP/bk_$i" 2>/dev/null ) &
done
wait
i=0
for F in "${FILES[@]}"; do
    i=$((i+1))
    read -r S SZ CT < "$TMP/bk_$i" 2>/dev/null
    SZ=${SZ:-0}
    if [ "$S" = "$FAKE_CODE" ] && [ "$SZ" -le $((FAKE_SIZE + 50)) ]; then continue; fi
    if [ "$S" = "200" ] && [ "$SZ" -gt 0 ]; then
        case "$F" in
            .env|wp-config.php|wp-config.php.bak|.git/config|.htpasswd) SEV="CRITICA" ;;
            *.sql|*.zip|config.php|test.php) SEV="ALTA" ;;
            *) SEV="MEDIA" ;;
        esac
        PROVA="GET /$F → HTTP $S | Size: $SZ bytes | Type: ${CT:-?}"
        if [ "$F" = ".DS_Store" ]; then
            DS_STR=$(strings "$TMP/filebody_$i" 2>/dev/null | grep -vE '^(Bud1|DSDB|ddsc1bool|vSrn|bplist|\.\.|\.$)' | grep -E '^[a-zA-Z0-9._-]{3,}$' | sort -u | head -n10 | tr '\n' ' ')
            if command -v python3 >/dev/null 2>&1 && python3 -c "import ds_store" 2>/dev/null; then
                DS_PY=$(python3 - "$TMP/filebody_$i" 2>/dev/null <<'PY'
import sys
from ds_store import DSStore
try:
    with DSStore.open(sys.argv[1]) as d:
        print(" ".join(str(e.filename) for e in d))
except Exception:
    pass
PY
)
                [ -n "$DS_PY" ] && DS_STR="$DS_PY"
            fi
            [ -n "$DS_STR" ] && PROVA="$PROVA | Strings: $DS_STR"
            add_falha "$SEV" "Arquivo exposto: /$F" "Vazamento de dados/estrutura." "$(html_escape "$PROVA")" "Remova do public_html e bloqueie no .htaccess." "Exposure"
            HTML_DIRS+="<li><b>/$F</b> (HTTP $S, $SZ bytes) — strings: $(html_escape "$DS_STR")</li>"
            for ENTRY in $DS_STR; do
                [ -z "$ENTRY" ] && continue
                EC=$(cget_status "${BASE_URL}/${ENTRY}")
                if [ "$EC" = "200" ]; then HTML_DIRS+="<li><b>/$ENTRY</b> (revelado via .DS_Store, HTTP 200)</li>"; fi
            done
        else
            add_falha "$SEV" "Arquivo exposto: /$F" "Vazamento de dados." "$(html_escape "$PROVA")" "Remova do public_html." "Exposure"
            HTML_DIRS+="<li><b>/$F</b> (HTTP $S, $SZ bytes)</li>"
        fi
    fi
done

echo -e "\n${AZUL}[7/11] Fuzzing de painéis e paths...${SEM_COR}"
FUZZ=("admin" "administrator" "login" "logon" "cpanel" "wp-admin" "wp-login.php" "dev" "staging" "api" "backup" "downloads" "uploads" "static" "assets" "cgi-bin/" ".git/" "phpmyadmin" "pma" "swagger-ui.html" "actuator" "actuator/env" "server-status" "server-info" "debug" "console" "system/" "download/" "vqmod/xml/" "vqmod/logs/error.log")
i=0
for ITEM in "${FUZZ[@]}"; do
    i=$((i+1))
    ( cget_status "${BASE_URL}/$ITEM" > "$TMP/fz_$i" 2>/dev/null ) &
done
wait
i=0
for ITEM in "${FUZZ[@]}"; do
    i=$((i+1))
    S=$(cat "$TMP/fz_$i" 2>/dev/null)
    if [ "$S" = "200" ] || [ "$S" = "403" ]; then HTML_DIRS+="<li><b>/$ITEM</b> (HTTP $S)</li>"; fi
done

echo -e "\n${AZUL}[8/11] Subdomínios comuns...${SEM_COR}"
SUBS=("admin" "dev" "staging" "api" "mail" "vpn" "test" "beta" "backup" "git" "db" "portal")
SUBDOM_HITS=""
for SUB in "${SUBS[@]}"; do
    H="${SUB}.${TARGET}"
    C=$(curl -sS --connect-timeout 5 --max-time 8 -o /dev/null -w '%{http_code}' -A "$UA" "https://${H}/" 2>/dev/null)
    if [ "$C" != "000" ]; then SUBDOM_HITS+="$H ($C) "; fi
done
if [ -n "$SUBDOM_HITS" ]; then add_falha "BAIXA" "Subdomínios ativos" "Superfície de ataque ampliada." "$SUBDOM_HITS" "Audite subdomínios e remova os não usados." "Recon"; else add_seguro "Subdomínios comuns inativos"; fi

echo -e "\n${AZUL}[9/11] Análise de JavaScript exposto...${SEM_COR}"
JS_URLS=$(echo "$BODY" | grep -oE 'src="[^"]+\.js[^"]*"' | sed -e 's/^src="//' -e 's/"$//' | sort -u | head -n 10)
JS_ALL=""
for J in $JS_URLS; do
    case "$J" in
        http*) JURL="$J" ;;
        /*)    JURL="${BASE_URL}$J" ;;
        *)     JURL="${BASE_URL}/$J" ;;
    esac
    JS_ALL+=$(cget "$JURL")
done
JS_KEYS=$(echo "$JS_ALL" | grep -oiE '(api[_-]?key|firebase|stripe|recaptcha|google[_ ]?maps)[^,;]{0,80}' | head -n 8)
if [ -n "$JS_KEYS" ]; then add_falha "MEDIA" "Possíveis chaves/endpoints em JS" "Exposição de segredos/clientes." "$(html_escape "$JS_KEYS")" "Mova segredos para backend e restrinja chaves." "JS"; fi

echo -e "\n${AZUL}[10/11] Portas web e varredura de conteúdo...${SEM_COR}"
PORTS_OPEN=""
if command -v timeout >/dev/null 2>&1; then
    PORTS=(80 443 3000 5000 8000 8080 8081 8443 8888 9000)
    i=0
    for PT in "${PORTS[@]}"; do
        i=$((i+1))
        ( timeout 2 bash -c "exec 3<>/dev/tcp/${TARGET}/${PT}" 2>/dev/null && echo "$PT" > "$TMP/port_$i" ) &
    done
    wait
    i=0
    for PT in "${PORTS[@]}"; do
        i=$((i+1))
        if [ -f "$TMP/port_$i" ]; then PORTS_OPEN+="$PT "; fi
    done
    EXTRA_PORTS=""
    for PT in $PORTS_OPEN; do
        case "$PT" in
            80|443) ;;
            *) EXTRA_PORTS+="$PT " ;;
        esac
    done
    if [ -n "$EXTRA_PORTS" ]; then
        add_falha "BAIXA" "Portas web adicionais: $EXTRA_PORTS" "Serviços extras." "Portas abertas: $PORTS_OPEN" "Feche portas não usadas." "Network"
    else
        add_seguro "Portas web (80/443)"
    fi
else
    echo -e "${AMARELO}[*] 'timeout' não disponível.${SEM_COR}"
fi

cat "$TMP/body.html" "$TMP"/page_*.html > "$TMP/all.html" 2>/dev/null
EMAILS=$(grep -oE '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}' "$TMP/all.html" 2>/dev/null | sort -u | head -n 10 | tr '\n' ' ')
AWS_KEYS=$(grep -oE 'AKIA[0-9A-Z]{16}' "$TMP/all.html" 2>/dev/null | sort -u | tr '\n' ' ')
IPS_INT=$(grep -oE '([0-9]{1,3}\.){3}[0-9]{1,3}' "$TMP/all.html" 2>/dev/null | grep -E '^(10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.)' | sort -u | head -n 10 | tr '\n' ' ')
TOKENS=$(grep -oiE '(api[_-]?key|token|secret|passwd|password)[\" ]*[:=][\" ]*[A-Za-z0-9_-]{8,}' "$TMP/all.html" 2>/dev/null | sort -u | head -n 8 | tr '\n' ' ')
if [ -n "$AWS_KEYS" ]; then add_falha "ALTA" "Chave AWS exposta no HTML" "Acesso a serviços AWS." "$(html_escape "$AWS_KEYS")" "Rotacione a chave." "Exposure"; fi
if [ -n "$IPS_INT" ]; then add_falha "BAIXA" "IPs internos expostos" "Vazam infraestrutura." "$(html_escape "$IPS_INT")" "Evite expor IPs internos." "Exposure"; fi
HTML_CONTEUDO=""
[ -n "$EMAILS" ] && HTML_CONTEUDO+="<p><strong>E-mails:</strong> $(html_escape "$EMAILS")</p>"
[ -n "$TOKENS" ] && HTML_CONTEUDO+="<p><strong>Tokens:</strong><br><code>$(html_escape "$TOKENS")</code></p>"
[ -n "$IPS_INT" ] && HTML_CONTEUDO+="<p><strong>IPs internos:</strong> $(html_escape "$IPS_INT")</p>"
[ -n "$AWS_KEYS" ] && HTML_CONTEUDO+="<p><strong>Chaves AWS:</strong> $(html_escape "$AWS_KEYS")</p>"
[ -z "$HTML_CONTEUDO" ] && HTML_CONTEUDO="<p>Nenhuma informação sensível encontrada.</p>"echo -e "\n${AZUL}[11/11] Gerando Relatórios (HTML/JSON/MD)...${SEM_COR}"
TOTAL_FALHAS=$((QTD_CRITICA+QTD_ALTA+QTD_MEDIA+QTD_BAIXA))
SCORE=$((100 - SCORE_PENALIDADE)); [ "$SCORE" -lt 0 ] && SCORE=0
if [ "$TOTAL_FALHAS" -gt 0 ]; then RESUMO_CLS="resumo-perigo"; else RESUMO_CLS="resumo-ok"; fi
FALHAS_HTML="$HTML_FALHAS"; [ -z "$FALHAS_HTML" ] && FALHAS_HTML="<p style='color:#3fb950;'><b>Nenhuma vulnerabilidade identificada.</b></p>"
DIRS_HTML="$HTML_DIRS"; [ -z "$DIRS_HTML" ] && DIRS_HTML="<li>Nenhum diretório/arquivo crítico encontrado.</li>"

# Logo da Raposa do Vazio embutida no relatório (abre offline, sem depender de internet)
LOGO_SRC="https://raw.githubusercontent.com/null-rd/null_scan/refs/heads/main/Logo.png"
SCRIPT_DIR="$(cd "$(dirname "$0")" 2>/dev/null && pwd)"
if [ -f "$SCRIPT_DIR/Logo.png" ] && command -v base64 >/dev/null 2>&1; then
    LOGO_SRC="data:image/png;base64,$(base64 -w0 "$SCRIPT_DIR/Logo.png" 2>/dev/null)"
fi

cat << EOF > "$REPORT"
<!DOCTYPE html>
<html lang="pt-BR">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <meta name="color-scheme" content="dark">
    <title>Auditoria - $TARGET</title>
    <style>
        :root { color-scheme: dark; --bg: #0d1117; --card: #161b22; --text: #c9d1d9; --border: #30363d; --danger: #f85149; --safe: #3fb950; }
        body { font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; background-color: var(--bg); color: var(--text); padding: 20px; line-height: 1.8; font-size: 16px; margin: 0; }
        .container { max-width: 800px; margin: 0 auto; }
        .header { text-align: center; padding: 40px 20px; border-bottom: 2px solid var(--border); margin-bottom: 30px; background: linear-gradient(180deg, #161b22 0%, #0d1117 100%); border-radius: 12px; }
        .logo { max-width: 120px; border-radius: 50%; margin-bottom: 20px; }
        h1 { color: #58a6ff; margin: 0; font-size: 2em; }
        .card { background-color: var(--card); border: 1px solid var(--border); border-radius: 12px; padding: 25px; margin-bottom: 25px; }
        h2 { color: #58a6ff; font-size: 1.3em; margin-top: 0; border-bottom: 1px solid var(--border); padding-bottom: 15px; }
        .resumo { font-size: 1.15em; font-weight: bold; text-align: center; padding: 20px; border-radius: 8px; margin-bottom: 20px; }
        .resumo-perigo { background: rgba(248, 81, 73, 0.2); border: 2px solid var(--danger); color: var(--danger); }
        .resumo-ok { background: rgba(63, 185, 80, 0.2); border: 2px solid var(--safe); color: var(--safe); }
        .badge { display: inline-block; padding: 2px 10px; border-radius: 12px; font-size: 0.75em; font-weight: bold; margin-bottom: 8px; }
        .sev-critica { background: rgba(248,81,73,.15); color: #f85149; border: 1px solid #f85149; }
        .sev-alta { background: rgba(255,144,68,.15); color: #ff9044; border: 1px solid #ff9044; }
        .sev-media { background: rgba(210,153,34,.15); color: #d29922; border: 1px solid #d29922; }
        .sev-baixa { background: rgba(88,166,255,.15); color: #58a6ff; border: 1px solid #58a6ff; }
        .falha { border-left: 4px solid var(--danger); padding-left: 15px; margin-bottom: 20px; }
        .falha h3 { color: var(--danger); margin-bottom: 5px; }
        .impacto { background: #010409; padding: 15px; border-radius: 6px; font-size: 0.95em; margin-top: 10px; }
        .prova { background: #000; padding: 15px; border-radius: 6px; font-family: monospace; color: #7ee787; font-size: 0.85em; overflow-x: auto; border: 1px solid var(--border); margin-top: 10px; white-space: pre-wrap; word-break: break-all; }
        .fix { background: rgba(63, 185, 80, 0.1); border-left: 4px solid var(--safe); padding: 15px; border-radius: 0 6px 6px 0; margin-top: 15px; color: var(--safe); }
        .info-box { background: #010409; padding: 15px; border-radius: 6px; font-family: monospace; border: 1px solid var(--border); margin-top: 10px; }
        .dir-list, .sites-list, .testes-list { list-style: none; padding: 0; margin: 0; }
        .dir-list li, .sites-list li { background: #010409; border: 1px solid var(--border); padding: 12px; margin-bottom: 8px; border-radius: 6px; font-family: monospace; word-break: break-all; }
        .testes-list li { padding: 5px 0; font-family: monospace; }
        .score { font-size: 1.4em; text-align: center; margin-top: 15px; color: #58a6ff; font-weight: bold; }
    </style>
</head>
<body>
    <div class="container">
        <div class="header">
            <img src="$LOGO_SRC" class="logo" alt="Raposa do Vazio — NullSec Labs">
            <h1>Relatório de Auditoria</h1>
            <p><strong>Alvo:</strong> $URL_ORIGINAL</p>
            <p><strong>Data:</strong> $(date +"%d/%m/%Y %H:%M")</p>
        </div>
        <div class="card">
            <h2>Resumo Executivo</h2>
            <div class="resumo $RESUMO_CLS">
                $TOTAL_FALHAS vulnerabilidade(s) encontrada(s)<br>
                <span style="font-size:0.8em;">CRÍTICAS: $QTD_CRITICA | ALTAS: $QTD_ALTA | MÉDIAS: $QTD_MEDIA | BAIXAS: $QTD_BAIXA</span>
            </div>
            <div class="score">Nota de Segurança: $SCORE / 100</div>
            <div class="info-box">
                <strong>IP:</strong> $IP<br>
                <strong>Servidor:</strong> ${SERVER:-Oculto}<br>
                <strong>Powered-By:</strong> ${XPOWERED:-Oculto}<br>
                <strong>Tecnologia:</strong> $CMS<br>
                <strong>Stack:</strong> $STACK<br>
                <strong>Certificado TLS:</strong> $CERT_INFO<br>
                <strong>Portas web abertas:</strong> ${PORTS_OPEN:-Nenhuma detectada}
            </div>
        </div>
        <div class="card">
            <h2>Detalhamento das Vulnerabilidades</h2>
            $FALHAS_HTML
        </div>
        <div class="card">
            <h2>Mapeamento do Site (Crawler — $N_TOTAL páginas)</h2>
            <ul class="sites-list">$HTML_SITES</ul>
        </div>
        <div class="card">
            <h2>Varredura de Conteúdo</h2>
            $HTML_CONTEUDO
        </div>
        <div class="card">
            <h2>Diretórios e Arquivos Interessantes</h2>
            <ul class="dir-list">$DIRS_HTML</ul>
        </div>
        <div class="card">
            <h2>Testes Realizados</h2>
            <ul class="testes-list">$HTML_TESTES</ul>
        </div>
        <div style="text-align: center; color: #8b949e; margin-top: 40px; font-size: 0.85em;">
            <p>Relatório gerado por <strong>null_scan v$VERSAO</strong></p>
            <p>© $(date +"%Y") NullSec Labs - null_rd</p>
            <p>🦊 o vazio que observa · caça falhas, sem virar vilão</p>
        </div>
    </div>
</body>
</html>
EOF

cat << EOF > "$REPORT_JSON"
{
  "ferramenta": "null_scan",
  "versao": "$VERSAO",
  "alvo": "$(json_escape "$URL_ORIGINAL")",
  "data": "$(date +"%Y-%m-%d %H:%M")",
  "ip": "$IP",
  "servidor": "$(json_escape "$SERVER")",
  "powered_by": "$(json_escape "$XPOWERED")",
  "cms": "$(json_escape "$CMS")",
  "stack": "$(json_escape "$STACK")",
  "score": $SCORE,
  "total": $TOTAL_FALHAS,
  "criticas": $QTD_CRITICA,
  "altas": $QTD_ALTA,
  "medias": $QTD_MEDIA,
  "baixas": $QTD_BAIXA,
  "falhas": [${JSON_FALHAS%,}]
}
EOF

cat << EOF > "$REPORT_MD"
# Relatório de Auditoria — $TARGET

- **Ferramenta:** null_scan v$VERSAO
- **Data:** $(date +"%d/%m/%Y %H:%M")
- **IP:** $IP
- **Servidor:** ${SERVER:-Oculto}
- **Powered-By:** ${XPOWERED:-Oculto}
- **CMS:** $CMS
- **Stack:** $STACK
- **Score:** $SCORE/100

## Resumo
- Críticas: $QTD_CRITICA | Altas: $QTD_ALTA | Médias: $QTD_MEDIA | Baixas: $QTD_BAIXA

## Falhas
$MD_FALHAS
EOF

echo -e "\n${AZUL}====================================================${SEM_COR}"
echo -e "${VERDE}                RESUMO DA AUDITORIA                 ${SEM_COR}"
echo -e "${AZUL}====================================================${SEM_COR}"
echo -e "  Alvo:     $URL_ORIGINAL"
echo -e "  IP:       $IP"
echo -e "  Servidor: ${SERVER:-Oculto}"
echo -e "  CMS:      $CMS"
echo -e "  Stack:    $STACK"
echo -e "  Nota:     $SCORE/100"
echo -e "${AZUL}----------------------------------------------------${SEM_COR}"
echo -e "  Vulnerabilidades: ${VERMELHO}$TOTAL_FALHAS${SEM_COR}"
echo -e "    CRÍTICAS: ${VERMELHO}$QTD_CRITICA${SEM_COR}   ALTAS: ${VERMELHO}$QTD_ALTA${SEM_COR}   MÉDIAS: ${AMARELO}$QTD_MEDIA${SEM_COR}   BAIXAS: ${AZUL}$QTD_BAIXA${SEM_COR}"
echo -e "${AZUL}====================================================${SEM_COR}"

if mkdir -p /sdcard/Download 2>/dev/null && cp "$REPORT" "$REPORT_JSON" "$REPORT_MD" /sdcard/Download/ 2>/dev/null; then
    echo -e "${AMARELO}  Relatórios: /sdcard/Download/{$REPORT,$REPORT_JSON,$REPORT_MD}${SEM_COR}"
else
    echo -e "${AMARELO}  Relatórios: $(pwd)/{$REPORT,$REPORT_JSON,$REPORT_MD}${SEM_COR}"
    echo -e "${VERMELHO}  [!] Sem permissão de storage — rode: termux-setup-storage${SEM_COR}"
fi
echo -e "${AZUL}====================================================${SEM_COR}\n"
