#!/bin/bash

# ==========================================
# null_scan v19.0 (The Ultimate Edition)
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
echo -e "${VERDE}     null_scan v19.0 (Ultimate Edition)            ${SEM_COR}"
echo -e "${AZUL}====================================================${SEM_COR}"
echo -e "${AMARELO}[*] Alvo: $URL_ORIGINAL${SEM_COR}\n"

IP=$(ping -c 1 "$TARGET" | grep -oP '\(\K[^)]+' | head -n 1)
HEADERS_RAW=$(curl -s -I -A "Mozilla/5.0" "$URL_ORIGINAL")
SERVER=$(echo "$HEADERS_RAW" | grep -i "Server:" | cut -d' ' -f2- | tr -d '\r')
BODY=$(curl -s -A "Mozilla/5.0" "$URL_ORIGINAL")
CMS="Desconhecido"
if echo "$BODY" | grep -qi "wp-content"; then CMS="WordPress"; fi

# Variáveis de Risco
RISCO_CSP="Seguro"; RISCO_XFRAME="Seguro"; RISCO_COOKIE="Seguro"
RISCO_SQLI="Seguro"; RISCO_XSS="Seguro"; RISCO_CMD="Seguro"
QTD_FALHAS=0

# 1. Testando Headers e Configs
echo -e "${AZUL}[1/5] Testando Headers e Cookies...${SEM_COR}"
if ! echo "$HEADERS_RAW" | grep -qi "Content-Security-Policy"; then RISCO_CSP="Vulnerável"; QTD_FALHAS=$((QTD_FALHAS+1)); echo -e "      ${VERMELHO}[!] CSP Ausente.${SEM_COR}"; else echo -e "      ${VERDE}[+] CSP Presente.${SEM_COR}"; fi
if ! echo "$HEADERS_RAW" | grep -qi "X-Frame-Options"; then RISCO_XFRAME="Vulnerável"; QTD_FALHAS=$((QTD_FALHAS+1)); echo -e "      ${VERMELHO}[!] X-Frame-Options Ausente.${SEM_COR}"; else echo -e "      ${VERDE}[+] X-Frame-Options Presente.${SEM_COR}"; fi
if echo "$HEADERS_RAW" | grep -i "Set-Cookie" | grep -qiv "HttpOnly"; then RISCO_COOKIE="Vulnerável"; QTD_FALHAS=$((QTD_FALHAS+1)); echo -e "      ${VERMELHO}[!] Cookie sem HttpOnly.${SEM_COR}"; else echo -e "      ${VERDE}[+] Cookies protegidos.${SEM_COR}"; fi

# 2. Testando Injeções
echo -e "\n${AZUL}[2/5] Testando Injeções (SQLi, XSS, CMD)...${SEM_COR}"
RESP_SQL=$(curl -s -w "\n%{http_code}" -A "Mozilla/5.0" "${URL_ORIGINAL}'")
STATUS_SQL=$(echo "$RESP_SQL" | tail -n1)
if [ "$STATUS_SQL" == "500" ] || echo "$RESP_SQL" | grep -qiE "sql syntax|mysql_fetch"; then 
    RISCO_SQLI="Vulnerável"; QTD_FALHAS=$((QTD_FALHAS+1)); echo -e "      ${VERMELHO}[!] SQLi Detectado! (Erro 500/MySQL)${SEM_COR}"
else 
    echo -e "      ${VERDE}[+] Sem erro de SQL na URL base.${SEM_COR}"
fi

XSS_PAYLOAD="<script>alert(1)</script>"
if curl -s -A "Mozilla/5.0" "${URL_ORIGINAL}${XSS_PAYLOAD}" | grep -q "$XSS_PAYLOAD"; then RISCO_XSS="Vulnerável"; QTD_FALHAS=$((QTD_FALHAS+1)); echo -e "      ${VERMELHO}[!] XSS Refletido Detectado!${SEM_COR}"; else echo -e "      ${VERDE}[+] Sem XSS Refletido.${SEM_COR}"; fi

if curl -s -A "Mozilla/5.0" "${URL_ORIGINAL};id" | grep -q "uid="; then RISCO_CMD="Vulnerável"; QTD_FALHAS=$((QTD_FALHAS+1)); echo -e "      ${VERMELHO}[!] Command Injection Detectado!${SEM_COR}"; else echo -e "      ${VERDE}[+] Sem Command Injection.${SEM_COR}"; fi

# 3. Fuzzing (Diretórios)
echo -e "\n${AZUL}[3/5] Fuzzing de Diretórios (30 caminhos)...${SEM_COR}"
WORDLIST=("admin" "login" "painel" "cpanel" "dev" "api" "test" "backup" "db" "sql" ".env" "wp-config.php" "config.php" "backup.zip" "backup.tar.gz" "backup.sql" "db.sql" ".git/config" "phpinfo.php" "info.php" "server-status" "robots.txt" "sitemap.xml" "crossdomain.xml" "clientaccesspolicy.xml" "web.config" "htaccess.txt" "debug.log" "error_log" "dump.sql")

FOUND_DIRS=""
for ITEM in "${WORDLIST[@]}"; do
    STATUS=$(curl -s -o /dev/null -w "%{http_code}" -A "Mozilla/5.0" "https://$TARGET/$ITEM")
    if [ "$STATUS" == "200" ] || [ "$STATUS" == "403" ]; then
        echo -e "      ${VERMELHO}[!] Encontrado: /$ITEM (HTTP $STATUS)${SEM_COR}"
        FOUND_DIRS+="<li><b>/$ITEM</b> (HTTP $STATUS)</li>"
    fi
done

# 4. Gerando Relatório
echo -e "\n${AZUL}[4/5] Gerando Relatório...${SEM_COR}"
cat << EOF > $REPORT
<!DOCTYPE html>
<html lang="pt-BR">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Auditoria - $TARGET</title>
    <style>
        :root { --bg: #0d1117; --card: #161b22; --text: #c9d1d9; --border: #30363d; --danger: #f85149; --safe: #3fb950; }
        body { font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; background-color: var(--bg); color: var(--text); padding: 20px; line-height: 1.8; font-size: 16px; }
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
EOF

if [ "$RISCO_CSP" == "Vulnerável" ]; then
    echo "<div class='falha'>
            <h3>Content-Security-Policy (CSP) Ausente</h3>
            <div class='impacto'><strong>Impacto:</strong> Sem essa política, o navegador não sabe quais scripts são confiáveis. Isso permite que atacantes injetem códigos maliciosos (XSS) para roubar dados dos usuários.</div>
            <p><strong>Prova (Headers retornados):</strong></p>
            <div class='prova'>$(echo "$HEADERS_RAW" | head -n 5 | tr -d '\r')</div>
            <div class='fix'><strong>Como corrigir:</strong> Adicione o header <code>Content-Security-Policy: default-src 'self';</code></div>
          </div>" >> $REPORT
fi

if [ "$RISCO_XFRAME" == "Vulnerável" ]; then
    echo "<div class='falha'>
            <h3>X-Frame-Options Ausente</h3>
            <div class='impacto'><strong>Impacto:</strong> O site pode ser carregado dentro de um iframe invisível em outro site (Clickjacking). O atacante pode enganar o usuário para clicar em botões perigosos sem saber.</div>
            <div class='fix'><strong>Como corrigir:</strong> Adicione o header <code>X-Frame-Options: DENY</code> ou <code>SAMEORIGIN</code>.</div>
          </div>" >> $REPORT
fi

if [ "$RISCO_COOKIE" == "Vulnerável" ]; then
    COOKIE_PROVA=$(echo "$HEADERS_RAW" | grep -i "Set-Cookie")
    echo "<div class='falha'>
            <h3>Cookie sem Flag HttpOnly</h3>
            <div class='impacto'><strong>Impacto:</strong> O cookie de sessão pode ser acessado via JavaScript. Se um atacante explorar um XSS, ele pode roubar a sessão do usuário.</div>
            <p><strong>Prova (Cookie enviado):</strong></p>
            <div class='prova'>$COOKIE_PROVA</div>
            <div class='fix'><strong>Como corrigir:</strong> Configure a flag <code>HttpOnly</code> e <code>Secure</code> nos cookies.</div>
          </div>" >> $REPORT
fi

if [ "$RISCO_SQLI" == "Vulnerável" ]; then
    echo "<div class='falha'>
            <h3>SQL Injection (Injeção de Banco de Dados)</h3>
            <div class='impacto'><strong>Impacto:</strong> Um atacante pode manipular ou roubar dados do banco.</div>
            <p><strong>Prova:</strong> Erro HTTP 500 ou erro de MySQL detectado ao inserir aspa.</p>
            <div class='fix'><strong>Como corrigir:</strong> Utilize Prepared Statements (PDO/MySQLi).</div>
          </div>" >> $REPORT
fi

if [ "$RISCO_XSS" == "Vulnerável" ]; then
    echo "<div class='falha'>
            <h3>Cross-Site Scripting (XSS Refletido)</h3>
            <div class='impacto'><strong>Impacto:</strong> Injeção de scripts maliciosos no navegador da vítima.</div>
            <p><strong>Prova:</strong> Payload <code><script>alert(1)</script></code> refletido.</p>
            <div class='fix'><strong>Como corrigir:</strong> Sanitize as entradas de usuário antes de exibir.</div>
          </div>" >> $REPORT
fi

if [ "$RISCO_CMD" == "Vulnerável" ]; then
    echo "<div class='falha'>
            <h3>Command Injection</h3>
            <div class='impacto'><strong>Impacto:</strong> Execução de comandos no servidor.</div>
            <p><strong>Prova:</strong> Comando <code>;id</code> executado.</p>
            <div class='fix'><strong>Como corrigir:</strong> Não passe inputs para funções como <code>system()</code> ou <code>exec()</code>.</div>
          </div>" >> $REPORT
fi

if [ "$QTD_FALHAS" -eq 0 ]; then echo "<p>Nenhuma falha crítica encontrada.</p>" >> $REPORT; fi
echo "</div>" >> $REPORT

echo "<div class='card'><h2>Diretórios e Arquivos Expostos</h2>" >> $REPORT
if [ -n "$FOUND_DIRS" ]; then
    echo "<ul class='dir-list'>$FOUND_DIRS</ul>" >> $REPORT
else
    echo "<p>Nenhum diretório crítico encontrado na wordlist.</p>" >> $REPORT
fi
echo "</div>" >> $REPORT

cat << EOF >> $REPORT
        <div style="text-align: center; color: #8b949e; margin-top: 40px; font-size: 0.85em;">
            <p>Relatório gerado por <strong>null_scan v19.0</strong></p>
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
