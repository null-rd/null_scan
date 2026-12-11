#!/bin/bash

# ==========================================
# null_scan v32.0 (Final Edition)
# Autor: null_rd (NullSec Labs)
# ==========================================

VERMELHO='\033[0;31m'
VERDE='\033[0;32m'
AZUL='\033[0;36m'
AMARELO='\033[1;33m'
SEM_COR='\033[0m'

if [ -z "$1" ]; then echo -e "${VERMELHO}[!] Uso: ./null_scan.sh https://site.com.br${SEM_COR}"; exit 1; fi

URL_ORIGINAL=$1
TARGET=$(echo "$1" | sed -e 's|^[^/]*//||' -e 's|/.*$||')
REPORT="relatorio_${TARGET}.html"

clear
echo -e "${AZUL}====================================================${SEM_COR}"
echo -e "${VERDE}     null_scan v32.0 (Final Edition)               ${SEM_COR}"
echo -e "${AZUL}====================================================${SEM_COR}"
echo -e "${AMARELO}[*] Alvo: $URL_ORIGINAL${SEM_COR}\n"

IP=$(ping -c 1 "$TARGET" | grep -oP '\(\K[^)]+' | head -n 1)
HEADERS_RAW=$(curl -s -I -A "Mozilla/5.0" "$URL_ORIGINAL")
SERVER=$(echo "$HEADERS_RAW" | grep -i "Server:" | cut -d' ' -f2- | tr -d '\r')
BODY=$(curl -s -A "Mozilla/5.0" "$URL_ORIGINAL")
CMS="Desconhecido"
if echo "$BODY" | grep -qi "wp-content"; then CMS="WordPress"; fi

QTD_FALHAS=0
HTML_FALHAS=""
HTML_TESTES=""

add_falha() {
    QTD_FALHAS=$((QTD_FALHAS+1))
    HTML_FALHAS+="<div class='falha'><h3>$1</h3><div class='impacto'><strong>Impacto:</strong> $2</div><div class='prova'><strong>Prova:</strong><br>$3</div><div class='fix'><strong>Como corrigir:</strong> $4</div></div>"
    HTML_TESTES+="<li><b style='color: #f85149;'>[VULNERÁVEL]</b> $1</li>"
}

add_seguro() {
    HTML_TESTES+="<li><b style='color: #3fb950;'>[SEGURO]</b> $1</li>"
}

# 1. HEADERS E COOKIES
echo -e "${AZUL}[1/7] Headers e Cookies...${SEM_COR}"
if ! echo "$HEADERS_RAW" | grep -qi "Content-Security-Policy"; then 
    add_falha "Content-Security-Policy (CSP) Ausente" "Sem essa política, o navegador não sabe quais scripts são confiáveis. Isso permite que atacantes injetem códigos maliciosos (XSS) para roubar dados dos usuários." "$(echo "$HEADERS_RAW" | head -n 5 | tr -d '\r')" "Adicione o header <code>Content-Security-Policy: default-src 'self';</code>"
else add_seguro "CSP Presente"; fi

if ! echo "$HEADERS_RAW" | grep -qi "X-Frame-Options"; then 
    add_falha "X-Frame-Options Ausente" "O site pode ser carregado dentro de um iframe invisível em outro site (Clickjacking). O atacante pode enganar o usuário para clicar em botões perigosos sem saber." "Headers sem X-Frame-Options." "Adicione o header <code>X-Frame-Options: DENY</code> ou <code>SAMEORIGIN</code>."
else add_seguro "X-Frame Presente"; fi

if echo "$HEADERS_RAW" | grep -i "Set-Cookie" | grep -qiv "HttpOnly"; then 
    add_falha "Cookie sem Flag HttpOnly" "O cookie de sessão pode ser acessado via JavaScript. Se um atacante explorar um XSS, ele pode roubar a sessão do usuário." "$(echo "$HEADERS_RAW" | grep -i "Set-Cookie")" "Configure a flag <code>HttpOnly</code> e <code>Secure</code> nos cookies."
else add_seguro "Cookie protegido"; fi

if ! echo "$HEADERS_RAW" | grep -qi "Strict-Transport-Security"; then 
    add_falha "HSTS Ausente" "Ataque Man-in-the-Middle. O navegador pode ser forçado a usar HTTP em vez de HTTPS." "Headers sem HSTS." "Adicione o header <code>Strict-Transport-Security: max-age=31536000; includeSubDomains</code>."
else add_seguro "HSTS Presente"; fi

# 2. INJEÇÕES
echo -e "\n${AZUL}[2/7] Injeções...${SEM_COR}"
RESP_SQL=$(curl -s -w "\n%{http_code}" -A "Mozilla/5.0" "${URL_ORIGINAL}'")
STATUS_SQL=$(echo "$RESP_SQL" | tail -n1)
if [ "$STATUS_SQL" == "500" ] || echo "$RESP_SQL" | grep -qiE "sql syntax|mysql_fetch"; then 
    add_falha "SQL Injection (Injeção de Banco de Dados)" "Um atacante pode manipular ou roubar dados do banco." "Erro HTTP 500 ou erro de MySQL detectado ao inserir aspa." "Utilize Prepared Statements (PDO/MySQLi)."
else add_seguro "SQL Injection"; fi

XSS_PAYLOAD="<script>alert(1)</script>"
if curl -s -A "Mozilla/5.0" "${URL_ORIGINAL}${XSS_PAYLOAD}" | grep -q "$XSS_PAYLOAD"; then 
    add_falha "Cross-Site Scripting (XSS Refletido)" "Injeção de scripts maliciosos no navegador da vítima." "Payload <code><script>alert(1)</script></code> refletido." "Sanitize as entradas de usuário antes de exibir."
else add_seguro "XSS Refletido"; fi

if curl -s -A "Mozilla/5.0" "${URL_ORIGINAL};id" | grep -q "uid="; then 
    add_falha "Command Injection" "Execução de comandos no servidor." "Comando <code>;id</code> executado." "Não passe inputs para funções como <code>system()</code> ou <code>exec()</code>."
else add_seguro "Command Injection"; fi

if curl -s -A "Mozilla/5.0" "${URL_ORIGINAL}?page=../../../../etc/passwd" | grep -q "root:x:0:0"; then 
    add_falha "LFI (Local File Inclusion)" "Leitura de arquivos internos do servidor." "Arquivo /etc/passwd exposto." "Bloqueie o acesso a caminhos relativos."
else add_seguro "LFI"; fi

# 3. CORS E REDIRECT
echo -e "\n${AZUL}[3/7] CORS e Redirect...${SEM_COR}"
CORS_TEST=$(curl -s -I -H "Origin: https://evil.com" -A "Mozilla/5.0" "$URL_ORIGINAL" | grep -i "Access-Control-Allow-Origin")
if echo "$CORS_TEST" | grep -q "\*\|evil.com"; then 
    add_falha "CORS Mal Configurado" "Qualquer site pode ler dados do usuário." "$CORS_TEST" "Restrinja o <code>Access-Control-Allow-Origin</code>."
else add_seguro "CORS"; fi

REDIRECT_TEST=$(curl -s -o /dev/null -w "%{redirect_url}" -A "Mozilla/5.0" "${URL_ORIGINAL}?url=https://evil.com")
if echo "$REDIRECT_TEST" | grep -q "evil.com"; then 
    add_falha "Open Redirect" "Redirecionamento para sites falsos (Phishing)." "Redirecionou para evil.com" "Valide o parâmetro <code>url</code>."
else add_seguro "Open Redirect"; fi

# 4. BACKUPS
echo -e "\n${AZUL}[4/7] Backups...${SEM_COR}"
FILES=(".env" "wp-config.php" "backup.sql" ".git/config" "backup.zip" "db.sql")
for FILE in "${FILES[@]}"; do
    STATUS=$(curl -s -o /dev/null -w "%{http_code}" -A "Mozilla/5.0" "https://$TARGET/$FILE")
    if [ "$STATUS" == "200" ]; then 
        add_falha "Arquivo Exposto: /$FILE" "Vazamento de dados sensíveis." "HTTP 200 - Arquivo acessível." "Remova o arquivo do diretório público."
    fi
done

# 5. FUZZING
echo -e "\n${AZUL}[5/7] Fuzzing de Diretórios...${SEM_COR}"
FOUND_DIRS=""
for ITEM in "admin" "login" "cpanel" "dev" "api" "phpinfo.php" "info.php" "robots.txt" "sitemap.xml" "error_log"; do
    STATUS=$(curl -s -o /dev/null -w "%{http_code}" -A "Mozilla/5.0" "https://$TARGET/$ITEM")
    if [ "$STATUS" == "200" ] || [ "$STATUS" == "403" ]; then
        FOUND_DIRS+="<li><b>/$ITEM</b> (HTTP $STATUS)</li>"
    fi
done

# 6. GERAR RELATÓRIO
echo -e "\n${AZUL}[6/7] Gerando Relatório...${SEM_COR}"
cat << EOF > $REPORT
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
        .resumo { font-size: 1.2em; font-weight: bold; text-align: center; padding: 20px; border-radius: 8px; margin-bottom: 20px; }
        .resumo-perigo { background: rgba(248, 81, 73, 0.2); border: 2px solid var(--danger); color: var(--danger); }
        .resumo-ok { background: rgba(63, 185, 80, 0.2); border: 2px solid var(--safe); color: var(--safe); }
        .falha { border-left: 4px solid var(--danger); padding-left: 15px; margin-bottom: 20px; }
        .falha h3 { color: var(--danger); margin-bottom: 5px; }
        .impacto { background: #010409; padding: 15px; border-radius: 6px; font-size: 0.95em; margin-top: 10px; }
        .prova { background: #000; padding: 15px; border-radius: 6px; font-family: monospace; color: #7ee787; font-size: 0.85em; overflow-x: auto; border: 1px solid var(--border); margin-top: 10px; }
        .fix { background: rgba(63, 185, 80, 0.1); border-left: 4px solid var(--safe); padding: 15px; border-radius: 0 6px 6px 0; margin-top: 15px; color: var(--safe); }
        .info-box { background: #010409; padding: 15px; border-radius: 6px; font-family: monospace; border: 1px solid var(--border); margin-top: 10px; }
        .dir-list { list-style: none; padding: 0; margin: 0; }
        .dir-list li { background: #010409; border: 1px solid var(--border); padding: 12px; margin-bottom: 8px; border-radius: 6px; font-family: monospace; }
        .testes-list { list-style: none; padding: 0; margin: 0; }
        .testes-list li { padding: 5px 0; font-family: monospace; }
    </style>
</head>
<body>
    <div class="container">
        <div class="header">
            <img src="https://raw.githubusercontent.com/null-rd/null_scan/refs/heads/main/Logo.png" class="logo">
            <h1>Relatório de Auditoria</h1>
            <p><strong>Alvo:</strong> $URL_ORIGINAL</p>
            <p><strong>Data:</strong> $(date +"%d/%m/%Y %H:%M")</p>
        </div>

        <div class="card">
            <h2>Resumo Executivo</h2>
            <div class="resumo $([ "$QTD_FALHAS" -gt 0 ] && echo 'resumo-perigo' || echo 'resumo-ok')">
                Foram encontradas $QTD_FALHAS falhas de segurança.
            </div>
            <div class="info-box">
                <strong>IP:</strong> $IP<br>
                <strong>Servidor:</strong> ${SERVER:-Oculto}<br>
                <strong>Tecnologia:</strong> $CMS
            </div>
        </div>

        <div class="card">
            <h2>Detalhamento das Vulnerabilidades</h2>
            $HTML_FALHAS
        </div>

        <div class="card">
            <h2>Testes Realizados</h2>
            <ul class="testes-list">
                $HTML_TESTES
            </ul>
        </div>

        <div class="card">
            <h2>Diretórios e Arquivos Expostos</h2>
            <ul class="dir-list">
                $( [ -n "$FOUND_DIRS" ] && echo "$FOUND_DIRS" || echo "<li>Nenhum diretório crítico encontrado.</li>" )
            </ul>
        </div>

        <div style="text-align: center; color: #8b949e; margin-top: 40px; font-size: 0.85em;">
            <p>Relatório gerado por <strong>null_scan v32.0</strong></p>
            <p>© $(date +"%Y") NullSec Labs - null_rd</p>
        </div>
    </div>
</body>
</html>
EOF

mkdir -p /sdcard/Download
cp $REPORT /sdcard/Download/

echo -e "\n${AZUL}====================================================${SEM_COR}"
echo -e "${VERDE}                RESUMO DA AUDITORIA                 ${SEM_COR}"
echo -e "${AZUL}====================================================${SEM_COR}"
echo -e "  Alvo: $TARGET"
echo -e "  Vulnerabilidades: ${VERMELHO}$QTD_FALHAS${SEM_COR}"
echo -e "${AZUL}----------------------------------------------------${SEM_COR}"
echo -e "${AMARELO}  Relatório: /sdcard/Download/$REPORT${SEM_COR}"
echo -e "${AZUL}====================================================${SEM_COR}\n"
