#!/bin/bash
# ================================================================
#  null_scan v33.0 — Reconhecimento de Segurança Web
#  Ambiente: Termux (Android, sem root)
#  Uso:      ./null_scan_v33.sh https://site.com.br
#  Deps:     pkg install curl
#            pkg install python openssl coreutils
# ================================================================

VERMELHO='\033[0;31m'; VERDE='\033[0;32m'; AZUL='\033[0;36m'; AMARELO='\033[1;33m'; ROXO='\033[0;35m'; SEM_COR='\033[0m'
VERSAO="33.0"
UA="Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36"
MAX_URLS=40
MAX_PARAM_TESTES=4

if [ -z "$1" ]; then echo -e "${VERMELHO}[!] Uso: ./null_scan_v33.sh https://site.com.br${SEM_COR}"; exit 1; fi
command -v curl >/dev/null 2>&1 || { echo -e "${VERMELHO}[!] curl não encontrado. Rode: pkg install curl${SEM_COR}"; exit 1; }

URL_ORIGINAL=$1
case "$URL_ORIGINAL" in http://*|https://*) ;; *) URL_ORIGINAL="https://$URL_ORIGINAL" ;; esac
SCHEME=$(echo "$URL_ORIGINAL" | sed 's|://.*||')
TARGET=$(echo "$URL_ORIGINAL" | sed -e 's|^[^/]*//||' -e 's|/.*$||')
[ -z "$TARGET" ] && { echo -e "${VERMELHO}[!] URL inválida.${SEM_COR}"; exit 1; }
BASE_URL="${SCHEME}://${TARGET}"
REPORT="relatorio_v33_${TARGET}.html"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

cget() { curl -sS --connect-timeout 8 --max-time 25 --max-redirs 5 --compressed --proto =http,=https -A "$UA" "$@" 2>/dev/null; }
cget_status() { cget -o /dev/null -w '%{http_code}' "$1"; }
cget_time()   { cget -o /dev/null -w '%{time_total}' "$1"; }
html_escape() { local s=$1; s=${s//&/&amp;}; s=${s//</&lt;}; s=${s//>/&gt;}; printf '%s' "$s"; }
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
HTML_FALHAS=""; HTML_TESTES=""; HTML_DIRS=""; HTML_SITES=""; HTML_CONTEUDO=""

add_falha() {
    case "$1" in
        CRITICA) QTD_CRITICA=$((QTD_CRITICA+1)); SEV_CLS="sev-critica"; LABEL="CRÍTICA" ;;
        ALTA)    QTD_ALTA=$((QTD_ALTA+1)); SEV_CLS="sev-alta"; LABEL="ALTA" ;;
        MEDIA)   QTD_MEDIA=$((QTD_MEDIA+1)); SEV_CLS="sev-media"; LABEL="MÉDIA" ;;
        *)       QTD_BAIXA=$((QTD_BAIXA+1)); SEV_CLS="sev-baixa"; LABEL="BAIXA" ;;
    esac
    HTML_FALHAS+="<div class='falha'><span class='badge $SEV_CLS'>$LABEL</span><h3>$(html_escape "$2")</h3><div class='impacto'><strong>Impacto:</strong> $(html_escape "$3")</div><div class='prova'><strong>Prova:</strong><br>$(html_escape "$4")</div><div class='fix'><strong>Como corrigir:</strong> $5</div></div>"
    HTML_TESTES+="<li><b style='color: #f85149;'>[VULNERÁVEL]</b> $(html_escape "$2")</li>"
}
add_seguro() { HTML_TESTES+="<li><b style='color: #3fb950;'>[SEGURO]</b> $(html_escape "$1")</li>"; }

clear
echo -e "${AZUL}====================================================${SEM_COR}"
echo -e "${VERDE}     null_scan v$VERSAO (Termux Edition)            ${SEM_COR}"
echo -e "${AZUL}====================================================${SEM_COR}"
echo -e "${AMARELO}[*] Alvo: $URL_ORIGINAL${SEM_COR}\n"

IP=$(resolve_ip)
echo -e "${ROXO}[+] IP resolvido: $IP${SEM_COR}"

META=$(cget -D "$TMP/headers.txt" -o "$TMP/body.html" -w '%{http_code} %{time_total}' "$URL_ORIGINAL")
CODE_MAIN=$(echo "$META" | awk '{print $1}')
T_BASELINE=$(echo "$META" | awk '{print $2}')
if [ -z "$CODE_MAIN" ] || [ "$CODE_MAIN" = "000" ]; then echo -e "${VERMELHO}[!] Falha de conexão.${SEM_COR}"; exit 1; fi
echo -e "${ROXO}[+] Homepage: HTTP $CODE_MAIN em ${T_BASELINE}s${SEM_COR}\n"

HEADERS_RAW=$(tr -d '\r' < "$TMP/headers.txt")
BODY=$(cat "$TMP/body.html")
SERVER=$(echo "$HEADERS_RAW" | grep -i '^Server:' | head -n1 | sed 's/^[Ss]erver: *//')
XPOWERED=$(echo "$HEADERS_RAW" | grep -i '^X-Powered-By:' | head -n1 | sed 's/^[Xx]-[Pp]owered-[Bb]y: *//')

CMS="Desconhecida"
echo "$BODY" | grep -qi "wp-content\|wp-includes" && CMS="WordPress"
[ "$CMS" = "Desconhecida" ] && echo "$BODY" | grep -qi "joomla" && CMS="Joomla"
[ "$CMS" = "Desconhecida" ] && echo "$BODY" | grep -qi "drupal" && CMS="Drupal"
[ "$CMS" = "Desconhecida" ] && echo "$BODY" | grep -qi "cdn.shopify.com" && CMS="Shopify"

STACK=""
echo "$HEADERS_RAW" | grep -qi "PHPSESSID" && STACK="${STACK:+$STACK + }PHP"
echo "$HEADERS_RAW" | grep -qi "JSESSIONID" && STACK="${STACK:+$STACK + }Java"
echo "$HEADERS_RAW" | grep -qi "connect.sid" && STACK="${STACK:+$STACK + }Node.js/Express"
echo "$HEADERS_RAW" | grep -qi "laravel_session" && STACK="${STACK:+$STACK + }Laravel"
echo "$HEADERS_RAW" | grep -qi "ASP.NET_SessionId" && STACK="${STACK:+$STACK + }ASP.NET"
echo "$HEADERS_RAW" | grep -qi "cf-ray" && STACK="${STACK:+$STACK + }Cloudflare"
[ -z "$STACK" ] && STACK="Não identificada"

if echo "$XPOWERED" | grep -qiE 'PHP/5\.'; then add_falha "MEDIA" "PHP 5.x em produção (EOL)" "PHP 5.x não recebe correções de segurança desde 2017." "$(html_escape "X-Powered-By: $XPOWERED")" "Atualize para PHP 8.x."; fi

echo -e "${AZUL}[1/10] Headers de segurança e Cookies...${SEM_COR}"
if ! echo "$HEADERS_RAW" | grep -qi "Content-Security-Policy"; then add_falha "MEDIA" "CSP Ausente" "Facilita ataques XSS." "$(html_escape "$(echo "$HEADERS_RAW" | head -n 6)")" "Adicione Content-Security-Policy."; else add_seguro "CSP presente"; fi
if ! echo "$HEADERS_RAW" | grep -qi "X-Frame-Options"; then add_falha "MEDIA" "X-Frame-Options Ausente" "Clickjacking." "Headers sem X-Frame-Options" "Adicione X-Frame-Options: SAMEORIGIN."; else add_seguro "X-Frame-Options presente"; fi
if ! echo "$HEADERS_RAW" | grep -qi "X-Content-Type-Options: *nosniff"; then add_falha "BAIXA" "X-Content-Type-Options Ausente" "MIME sniffing." "Header ausente" "Adicione nosniff."; else add_seguro "X-Content-Type-Options presente"; fi
if ! echo "$HEADERS_RAW" | grep -qi "Strict-Transport-Security"; then [ "$SCHEME" = "https" ] && add_falha "MEDIA" "HSTS Ausente" "MITM." "Header ausente" "Adicione HSTS."; else add_seguro "HSTS presente"; fi
if ! echo "$HEADERS_RAW" | grep -qi "Referrer-Policy"; then add_falha "BAIXA" "Referrer-Policy Ausente" "Vazamento de URL." "Header ausente" "Adicione Referrer-Policy."; else add_seguro "Referrer-Policy presente"; fi
if ! echo "$HEADERS_RAW" | grep -qi "Permissions-Policy"; then add_falha "BAIXA" "Permissions-Policy Ausente" "Sem controle de features." "Header ausente" "Adicione Permissions-Policy."; else add_seguro "Permissions-Policy presente"; fi
COOKIE_LINES=$(echo "$HEADERS_RAW" | grep -i '^Set-Cookie:')
if [ -n "$COOKIE_LINES" ]; then
    CK_NOHO=$(echo "$COOKIE_LINES" | grep -vi "HttpOnly")
    if [ -n "$CK_NOHO" ]; then add_falha "ALTA" "Cookie sem HttpOnly" "Roubo de sessão." "$(html_escape "$CK_NOHO")" "Adicione HttpOnly."; else add_seguro "Cookies com HttpOnly"; fi
    CK_NOSEC=$(echo "$COOKIE_LINES" | grep -vi "Secure")
    if [ "$SCHEME" = "https" ] && [ -n "$CK_NOSEC" ]; then add_falha "MEDIA" "Cookie sem Secure" "Cookie em HTTP." "$(html_escape "$CK_NOSEC")" "Adicione Secure."; fi
else add_seguro "Cookies (nenhum emitido)"; fi

echo -e "\n${AZUL}[2/10] TLS/SSL...${SEM_COR}"
CERT_INFO="N/A (HTTP)"
if [ "$SCHEME" = "https" ]; then
    if command -v openssl >/dev/null 2>&1; then
        CERT_END=$(echo | openssl s_client -connect "${TARGET}:443" -servername "$TARGET" 2>/dev/null | openssl x509 -noout -enddate 2>/dev/null | cut -d= -f2-)
        if [ -n "$CERT_END" ]; then
            END_EPOCH=$(date -d "$CERT_END" +%s 2>/dev/null)
            if [ -n "$END_EPOCH" ]; then
                DAYS_LEFT=$(( (END_EPOCH - $(date +%s)) / 86400 ))
                CERT_INFO="$CERT_END ($DAYS_LEFT dias)"
                if [ "$DAYS_LEFT" -le 0 ]; then add_falha "ALTA" "Certificado expirado" "MITM." "notAfter: $CERT_END" "Renove."; 
                elif [ "$DAYS_LEFT" -le 15 ]; then add_falha "MEDIA" "Certificado expira em breve" "Risco de queda." "notAfter: $CERT_END" "Renove."; 
                else add_seguro "Certificado válido ($DAYS_LEFT dias)"; fi
            fi
        fi
    else CERT_INFO="Não verificado (openssl ausente)"; add_seguro "Certificado (openssl ausente)"; fi
    META_HTTP=$(cget -o /dev/null -w '%{http_code} %{redirect_url}' "http://$TARGET/")
    C_HTTP=$(echo "$META_HTTP" | awk '{print $1}')
    R_HTTP=$(echo "$META_HTTP" | awk '{print $2}')
    case "$C_HTTP" in
        301|302|307|308) case "$R_HTTP" in https://*) add_seguro "HTTP→HTTPS" ;; *) add_falha "BAIXA" "Redirect HTTP inesperado" "Pode levar a site externo." "HTTP → $C_HTTP → ${R_HTTP:-}" "Ajuste 301 para HTTPS." ;; esac ;;
        000) add_seguro "HTTP não responde" ;;
        *) add_falha "BAIXA" "HTTP sem redirect" "Usuário em HTTP puro." "http://$TARGET/ → $C_HTTP" "Ative 301 e HSTS." ;;
    esac
else add_falha "ALTA" "Site sem HTTPS" "Dados em texto puro." "Alvo usa http" "Migre para HTTPS."; fi

echo -e "\n${AZUL}[3/10] Métodos, CORS, Host e Redirect...${SEM_COR}"
OPTIONS_RAW=$(cget -X OPTIONS -D - -o /dev/null "$URL_ORIGINAL")
ALLOW=$(echo "$OPTIONS_RAW" | tr -d '\r' | grep -i '^Allow:' | head -n1 | sed 's/^[Aa]llow: *//')
if echo "$ALLOW" | grep -qi "TRACE"; then add_falha "MEDIA" "TRACE habilitado" "XST." "Allow: $ALLOW" "Desabilite TRACE."; else add_seguro "TRACE ausente"; fi
if echo "$ALLOW" | grep -qi "PUT"; then add_falha "BAIXA" "PUT habilitado" "Sobrescrever arquivos." "Allow: $ALLOW" "Restrinja métodos."; fi
if echo "$ALLOW" | grep -qi "DELETE"; then add_falha "BAIXA" "DELETE habilitado" "Excluir recursos." "Allow: $ALLOW" "Restrinja métodos."; fi

CORS_HDRS=$(cget -D - -o /dev/null -H "Origin: https://evil.com" "$URL_ORIGINAL")
ACAO=$(echo "$CORS_HDRS" | tr -d '\r' | grep -i '^Access-Control-Allow-Origin:' | head -n1)
if echo "$ACAO" | grep -qi "evil.com"; then add_falha "MEDIA" "CORS reflete origem" "Leitura de API." "$(html_escape "$ACAO")" "Valide origem."; else add_seguro "CORS restrito"; fi

HOST_HITS=$(cget -H "Host: nullscan-evil.example" "$URL_ORIGINAL" | grep -c "nullscan-evil")
if [ "$HOST_HITS" -gt 0 ]; then add_falha "MEDIA" "Host Header Injection" "Cache poisoning." "Host: nullscan-evil apareceu $HOST_HITS vez(es)" "Valide Host."; else add_seguro "Host Header não refletido"; fi

OR_FOUND=""
for P in "url" "redirect" "next" "return" "redir" "r" "dest" "destination"; do
    R=$(cget -o /dev/null -w '%{redirect_url}' "${URL_ORIGINAL}?${P}=https://evil.com")
    case "$R" in *evil.com*) OR_FOUND="$P"; break ;; esac
done
if [ -n "$OR_FOUND" ]; then add_falha "MEDIA" "Open Redirect (?$OR_FOUND)" "Phishing." "GET ?$OR_FOUND=evil.com" "Valide destino."; else add_seguro "Open Redirect"; fi

echo -e "\n${AZUL}[4/10] Crawler...${SEM_COR}"
URLS_RAW="$TMP/urls_raw.txt"; : > "$URLS_RAW"
add_site_url() {
    local u=$1
    if [ -z "$u" ]; then return 0; fi
    if echo "$u" | grep -qE '^(mailto:|javascript:|tel:|data:|#)'; then return 0; fi
    u=$(echo "$u" | cut -d'#' -f1)
    if echo "$u" | grep -q '^//'; then u="${SCHEME}:$u"; fi
    if echo "$u" | grep -q '^/'; then u="${BASE_URL}$u"; fi
    local hostpart=$(echo "$u" | sed -e 's|^[^/]*//||' -e 's|/.*$||')
    if [ "$hostpart" = "$TARGET" ]; then echo "$u" >> "$URLS_RAW"; fi
    return 0
}
SMAP=$(cget "${BASE_URL}/sitemap.xml")
echo "$SMAP" | grep -o '<loc>[^<]*' | sed 's/^<loc>//;s/^[[:space:]]*//' | while IFS= read -r U; do add_site_url "$U"; done
echo "$BODY" | grep -o 'href="[^"]*"' | sed -e 's/^href="//' -e 's/"$//' | while IFS= read -r L; do add_site_url "$L"; done
ROBOTS=$(cget "${BASE_URL}/robots.txt")
echo "$ROBOTS" | grep -i '^Disallow:' | sed 's/^[Dd]isallow: *//' | while IFS= read -r P; do [ -n "$P" ] && add_site_url "${BASE_URL}${P%/}"; done
sort -u "$URLS_RAW" | grep -v "^${BASE_URL}$" | head -n "$MAX_URLS" > "$TMP/urls_final.txt"
N_TOTAL=$(wc -l < "$TMP/urls_final.txt")
PARAM_URLS="$TMP/urls_param.txt"; : > "$PARAM_URLS"
i=0
while IFS= read -r U; do
    i=$((i+1)); CODE=$(cget -o "$TMP/page_$i.html" -w '%{http_code}' "$U")
    case "$U" in */) if [ "$CODE" = "200" ] && grep -qi "Index of" "$TMP/page_$i.html" 2>/dev/null; then add_falha "MEDIA" "Directory Listing ($U)" "Listagem de arquivos." "HTTP 200 com 'Index of'" "Desabilite autoindex."; fi ;; esac
    if echo "$U" | grep -q '?'; then echo "$U" >> "$PARAM_URLS"; fi
    HTML_SITES+="<li><b>$(html_escape "$U")</b> → HTTP $CODE</li>"
done < "$TMP/urls_final.txt"
[ -n "$HTML_SITES" ] || HTML_SITES="<li>Nenhuma URL mapeada.</li>"

echo -e "\n${AZUL}[5/10] Injeções...${SEM_COR}"
SQLI_FOUND=0
head -n "$MAX_PARAM_TESTES" "$PARAM_URLS" > "$TMP/sqli_cand.txt"
if [ ! -s "$TMP/sqli_cand.txt" ]; then
    case "$URL_ORIGINAL" in *\?*) echo "${URL_ORIGINAL}&id=" >> "$TMP/sqli_cand.txt"; echo "${URL_ORIGINAL}&q=" >> "$TMP/sqli_cand.txt" ;; *) echo "${URL_ORIGINAL}?id=" >> "$TMP/sqli_cand.txt"; echo "${URL_ORIGINAL}?q=" >> "$TMP/sqli_cand.txt" ;; esac
fi
sqli_test() {
    local U=$1 P=$2 TB TT UE EBODY BT BF L1 L2 DIFF REF
    TB=$(cget_time "$U")
    UE=$(make_payload "$U" "$P" "1%27")
    EBODY=$(cget "$UE")
    if echo "$EBODY" | grep -qiE "sql syntax|mysql_fetch|valid MySQL input|warning.*mysql|PostgreSQL|psql|SQLite|ORA-[0-9]+|Microsoft SQL|Unclosed quotation mark|syntax error near|unexpected token"; then SQLI_SEV="CRITICA"; SQLI_MSG="SQL Injection (erros do banco)"; SQLI_PROOF="$U → $UE"; return 0; fi
    TT=$(cget_time "$(make_payload "$U" "$P" "1%27+AND+SLEEP(5)--+")")
    DIFF=$(awk -v a="$TT" -v b="$TB" 'BEGIN{d=a-b; if(d<0)d=-d; printf "%.1f", d}')
    if awk -v d="$DIFF" 'BEGIN{exit !(d>=3.0)}'; then SQLI_SEV="ALTA"; SQLI_MSG="SQL Injection (time-based)"; SQLI_PROOF="Normal: ${TB}s | SLEEP(5): ${TT}s | Dif: ${DIFF}s"; return 0; fi
    BT=$(make_payload "$U" "$P" "1%27+AND+%271%27=%271")
    BF=$(make_payload "$U" "$P" "1%27+AND+%271%27=%272")
    L1=$(cget -o /dev/null -w '%{size_download}' "$BT"); L2=$(cget -o /dev/null -w '%{size_download}' "$BF")
    if [ "$L1" -gt "$L2" ]; then DIFF=$((L1-L2)); else DIFF=$((L2-L1)); fi
    REF=$((L1/5)); [ "$REF" -lt 100 ] && REF=100
    if [ "$DIFF" -gt "$REF" ]; then SQLI_SEV="ALTA"; SQLI_MSG="SQL Injection (boolean-based)"; SQLI_PROOF="True: $L1 bytes | False: $L2 bytes | Dif: $DIFF bytes"; return 0; fi
    return 1
}
while IFS= read -r CU; do
    [ -z "$CU" ] && continue; P=$(first_param "$CU"); [ -z "$P" ] && continue
    SQLI_SEV=""; SQLI_MSG=""; SQLI_PROOF=""
    if sqli_test "$CU" "$P"; then add_falha "$SQLI_SEV" "$SQLI_MSG" "Leitura/alteração do banco." "$(html_escape "$SQLI_PROOF")" "Use Prepared Statements."; SQLI_FOUND=1; break; fi
done < "$TMP/sqli_cand.txt"
[ "$SQLI_FOUND" -eq 1 ] || add_seguro "SQL Injection"

XSS_MARKER="nsc$(date +%s)${RANDOM}"; XSS_FOUND=0
if cget "${URL_ORIGINAL}<script>alert(1)</script>" | grep -q "<script>alert(1)</script>"; then add_falha "ALTA" "XSS Refletido (path)" "Execução de script." "GET ${URL_ORIGINAL}<script>alert(1)</script>" "Escape a saída."; XSS_FOUND=1; fi
if [ "$XSS_FOUND" -eq 0 ]; then
    XSS_CAND="$TMP/xss_cand.txt"; head -n 3 "$PARAM_URLS" > "$XSS_CAND"
    if [ ! -s "$XSS_CAND" ]; then case "$URL_ORIGINAL" in *\?*) echo "${URL_ORIGINAL}&q=" >> "$XSS_CAND" ;; *) echo "${URL_ORIGINAL}?q=" >> "$XSS_CAND" ;; esac; fi
    while IFS= read -r XU; do
        [ -z "$XU" ] && continue; P=$(first_param "$XU"); [ -z "$P" ] && continue
        XU2=$(make_payload "$XU" "$P" "$XSS_MARKER")
        if cget "$XU2" | grep -q "$XSS_MARKER"; then add_falha "ALTA" "XSS Refletido ($P)" "Execução de script." "GET $XU2 → marcador '$XSS_MARKER'" "Sanitize a entrada."; XSS_FOUND=1; break; fi
    done < "$XSS_CAND"
    [ "$XSS_FOUND" -eq 1 ] || add_seguro "XSS Refletido"
fi

CI_PROOF=""
if cget "${URL_ORIGINAL};id" | grep -q "uid="; then CI_PROOF="${URL_ORIGINAL};id"; elif cget "${URL_ORIGINAL}|id" | grep -q "uid="; then CI_PROOF="${URL_ORIGINAL}|id"; fi
if [ -n "$CI_PROOF" ]; then add_falha "CRITICA" "Command Injection (RCE)" "Execução de comandos." "$(html_escape "$CI_PROOF")" "Nunca use system()/exec()."; else add_seguro "Command Injection"; fi

LFI_FOUND=""
for LP in "page" "file" "template"; do
    case "$URL_ORIGINAL" in *\?*) LURL="${URL_ORIGINAL}&${LP}=../../../../etc/passwd" ;; *) LURL="${URL_ORIGINAL}?${LP}=../../../../etc/passwd" ;; esac
    if cget "$LURL" | grep -q "root:x:0:0"; then LFI_FOUND="$LURL"; break; fi
done
if [ -n "$LFI_FOUND" ]; then add_falha "ALTA" "LFI" "Leitura de arquivos." "$(html_escape "$LFI_FOUND")" "Use whitelist."; else add_seguro "LFI"; fi

echo -e "\n${AZUL}[6/10] Arquivos sensíveis...${SEM_COR}"
FILES=(".env" ".git/config" ".svn/entries" ".htaccess" ".htpasswd" "wp-config.php" "wp-config.php.bak" "config.php" "backup.sql" "dump.sql" "db.sql" "backup.zip" "site.zip" ".DS_Store" "crossdomain.xml" "web.config" "server-status" "server-info" "phpinfo.php" "info.php" "test.php" "error_log")
i=0
for F in "${FILES[@]}"; do i=$((i+1)); ( cget_status "${BASE_URL}/$F" > "$TMP/bk_$i" 2>/dev/null ) & done
wait
i=0
for F in "${FILES[@]}"; do
    i=$((i+1)); S=$(cat "$TMP/bk_$i" 2>/dev/null)
    if [ "$S" = "200" ]; then
        case "$F" in .env|wp-config.php|wp-config.php.bak|.git/config|.htpasswd) SEV="CRITICA" ;; *.sql|*.zip|config.php|test.php) SEV="ALTA" ;; *) SEV="MEDIA" ;; esac
        add_falha "$SEV" "Arquivo exposto: /$F" "Vazamento de dados." "GET /$F → 200" "Remova do public_html."
        HTML_DIRS+="<li><b>/$F</b> (HTTP 200)</li>"
    fi
done
echo -e "\n${AZUL}[7/10] Fuzzing...${SEM_COR}"
FUZZ=("admin" "administrator" "login" "logon" "cpanel" "wp-admin" "wp-login.php" "dev" "staging" "api" "backup" "downloads" "uploads" "static" "assets" "cgi-bin/" ".git/" "phpmyadmin" "pma" "swagger-ui.html" "actuator")
i=0
for ITEM in "${FUZZ[@]}"; do i=$((i+1)); ( cget_status "${BASE_URL}/$ITEM" > "$TMP/fz_$i" 2>/dev/null ) & done
wait
i=0
for ITEM in "${FUZZ[@]}"; do i=$((i+1)); S=$(cat "$TMP/fz_$i" 2>/dev/null); if [ "$S" = "200" ] || [ "$S" = "403" ]; then HTML_DIRS+="<li><b>/$ITEM</b> (HTTP $S)</li>"; fi; done

echo -e "\n${AZUL}[8/10] Portas web...${SEM_COR}"
PORTS_OPEN=""
if command -v timeout >/dev/null 2>&1; then
    PORTS=(80 443 3000 5000 8000 8080 8081 8443 8888 9000); i=0
    for PT in "${PORTS[@]}"; do i=$((i+1)); ( timeout 2 bash -c "exec 3<>/dev/tcp/${TARGET}/${PT}" 2>/dev/null && echo "$PT" > "$TMP/port_$i" ) & done
    wait
    i=0
    for PT in "${PORTS[@]}"; do i=$((i+1)); if [ -f "$TMP/port_$i" ]; then PORTS_OPEN+="$PT "; fi; done
    EXTRA_PORTS=""
    for PT in $PORTS_OPEN; do case "$PT" in 80|443) ;; *) EXTRA_PORTS+="$PT " ;; esac; done
    if [ -n "$EXTRA_PORTS" ]; then add_falha "BAIXA" "Portas web adicionais: $EXTRA_PORTS" "Serviços extras." "Portas abertas: $PORTS_OPEN" "Feche portas não usadas."; else add_seguro "Portas web (80/443)"; fi
else echo -e "${AMARELO}[*] 'timeout' não disponível (pkg install coreutils).${SEM_COR}"; fi

echo -e "\n${AZUL}[9/10] Varredura de conteúdo...${SEM_COR}"
cat "$TMP/body.html" "$TMP"/page_*.html > "$TMP/all.html" 2>/dev/null
EMAILS=$(grep -oE '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}' "$TMP/all.html" 2>/dev/null | sort -u | head -n 10 | tr '\n' ' ')
AWS_KEYS=$(grep -oE 'AKIA[0-9A-Z]{16}' "$TMP/all.html" 2>/dev/null | sort -u | tr '\n' ' ')
IPS_INT=$(grep -oE '([0-9]{1,3}\.){3}[0-9]{1,3}' "$TMP/all.html" 2>/dev/null | grep -E '^(10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.)' | sort -u | head -n 10 | tr '\n' ' ')
TOKENS=$(grep -oiE '(api[_-]?key|token|secret|passwd|password)[\" ]*[:=][\" ]*[A-Za-z0-9_-]{8,}' "$TMP/all.html" 2>/dev/null | sort -u | head -n 8 | tr '\n' ' ')
if [ -n "$AWS_KEYS" ]; then add_falha "ALTA" "Chave AWS exposta no HTML" "Acesso a serviços AWS." "$(html_escape "$AWS_KEYS")" "Rotacione a chave."; fi
if [ -n "$IPS_INT" ]; then add_falha "BAIXA" "IPs internos expostos" "Vazam infraestrutura." "$(html_escape "$IPS_INT")" "Evite expor IPs internos."; fi
HTML_CONTEUDO=""
[ -n "$EMAILS" ] && HTML_CONTEUDO+="<p><strong>E-mails:</strong> $(html_escape "$EMAILS")</p>"
[ -n "$TOKENS" ] && HTML_CONTEUDO+="<p><strong>Tokens:</strong><br><code>$(html_escape "$TOKENS")</code></p>"
[ -n "$IPS_INT" ] && HTML_CONTEUDO+="<p><strong>IPs internos:</strong> $(html_escape "$IPS_INT")</p>"
[ -n "$AWS_KEYS" ] && HTML_CONTEUDO+="<p><strong>Chaves AWS:</strong> $(html_escape "$AWS_KEYS")</p>"
[ -z "$HTML_CONTEUDO" ] && HTML_CONTEUDO="<p>Nenhuma informação sensível encontrada.</p>"

echo -e "\n${AZUL}[10/10] Gerando Relatório...${SEM_COR}"
TOTAL_FALHAS=$((QTD_CRITICA+QTD_ALTA+QTD_MEDIA+QTD_BAIXA))
SCORE=$((100 - (QTD_CRITICA*12 + QTD_ALTA*8 + QTD_MEDIA*4 + QTD_BAIXA*2))); [ "$SCORE" -lt 0 ] && SCORE=0
if [ "$TOTAL_FALHAS" -gt 0 ]; then RESUMO_CLS="resumo-perigo"; else RESUMO_CLS="resumo-ok"; fi
FALHAS_HTML="$HTML_FALHAS"; [ -z "$FALHAS_HTML" ] && FALHAS_HTML="<p style='color:#3fb950;'><b>Nenhuma vulnerabilidade identificada.</b></p>"
DIRS_HTML="$HTML_DIRS"; [ -z "$DIRS_HTML" ] && DIRS_HTML="<li>Nenhum diretório/arquivo crítico encontrado.</li>"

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
            <img src="https://raw.githubusercontent.com/null-rd/null_scan/refs/heads/main/Logo.png" class="logo" alt="null_scan">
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
        </div>
    </div>
</body>
</html>
EOF

echo -e "\n${AZUL}====================================================${SEM_COR}"
echo -e "${VERDE}                RESUMO DA AUDITORIA                 ${SEM_COR}"
echo -e "${AZUL}====================================================${SEM_COR}"
echo -e "  Alvo:     $URL_ORIGINAL"
echo -e "  IP:       $IP"
echo -e "  Servidor: ${SERVER:-Oculto}"
echo -e "  Stack:    $STACK"
echo -e "  Nota:     $SCORE/100"
echo -e "${AZUL}----------------------------------------------------${SEM_COR}"
echo -e "  Vulnerabilidades: ${VERMELHO}$TOTAL_FALHAS${SEM_COR}"
echo -e "    CRÍTICAS: ${VERMELHO}$QTD_CRITICA${SEM_COR}   ALTAS: ${VERMELHO}$QTD_ALTA${SEM_COR}   MÉDIAS: ${AMARELO}$QTD_MEDIA${SEM_COR}   BAIXAS: ${AZUL}$QTD_BAIXA${SEM_COR}"
echo -e "${AZUL}====================================================${SEM_COR}"

if mkdir -p /sdcard/Download 2>/dev/null && cp "$REPORT" /sdcard/Download/ 2>/dev/null; then
    echo -e "${AMARELO}  Relatório: /sdcard/Download/$REPORT${SEM_COR}"
else
    echo -e "${AMARELO}  Relatório: $(pwd)/$REPORT${SEM_COR}"
    echo -e "${VERMELHO}  [!] Sem permissão de storage — rode: termux-setup-storage${SEM_COR}"
fi
echo -e "${AZUL}====================================================${SEM_COR}\n"
