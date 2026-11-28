#!/bin/bash

# ==========================================
# null_scan v11.0 (Final Edition)
# Autor: null_rd (NullSec Labs)
# ==========================================

VERMELHO='\033[0;31m'
VERDE='\033[0;32m'
AZUL='\033[0;36m'
AMARELO='\033[1;33m'
SEM_COR='\033[0m'

if [ -z "$1" ]; then 
    clear
    echo -e "${AZUL}====================================================${SEM_COR}"
    echo -e "${VERDE}     null_scan v11.0 (by NullSec Labs)             ${SEM_COR}"
    echo -e "${AZUL}====================================================${SEM_COR}"
    echo -e "${VERMELHO}[!] Erro: Digite a URL do alvo.${SEM_COR}"
    echo -e "Exemplo: ./null_scan.sh https://site.com.br"
    exit 1
fi

URL_ORIGINAL=$1
TARGET=$(echo "$1" | sed -e 's|^[^/]*//||' -e 's|/.*$||')
REPORT="relatorio_${TARGET}.html"

clear
echo -e "${AZUL}====================================================${SEM_COR}"
echo -e "${VERDE}     null_scan v11.0 (by NullSec Labs)             ${SEM_COR}"
echo -e "${AZUL}====================================================${SEM_COR}"
echo -e "${AMARELO}[*] URL Alvo: $URL_ORIGINAL${SEM_COR}"
echo -e "${AMARELO}[*] Domínio Base: $TARGET${SEM_COR}\n"

cat << EOF > $REPORT
<!DOCTYPE html>
<html lang="pt-BR">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>null_scan v11.0 - $TARGET</title>
    <style>
        body { font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif; background-color: #0d1117; color: #c9d1d9; margin: 0; padding: 20px; line-height: 1.6; }
        .container { max-width: 800px; margin: 0 auto; }
        .header { text-align: center; padding: 30px 20px; border-bottom: 2px solid #30363d; margin-bottom: 30px; background: linear-gradient(180deg, #161b22 0%, #0d1117 100%); border-radius: 8px; }
        .logo { max-width: 150px; border-radius: 50%; margin-bottom: 15px; box-shadow: 0 0 20px rgba(88, 166, 255, 0.2); }
        h1 { color: #58a6ff; margin: 0; font-size: 2.2em; letter-spacing: -0.5px; }
        .meta { color: #8b949e; font-size: 0.95em; margin-top: 10px; }
        .card { background-color: #161b22; border: 1px solid #30363d; border-radius: 8px; padding: 20px; margin-bottom: 20px; box-shadow: 0 4px 6px rgba(0,0,0,0.3); }
        h2 { color: #c9d1d9; font-size: 1.3em; margin-top: 0; border-bottom: 1px solid #30363d; padding-bottom: 10px; display: flex; align-items: center; gap: 10px; }
        .status { padding: 12px 15px; border-radius: 6px; margin-bottom: 15px; border-left: 4px solid; font-weight: 500; font-size: 0.95em; }
        .status-danger { background-color: rgba(248, 81, 73, 0.1); border-color: #f85149; color: #ff7b72; }
        .status-warning { background-color: rgba(210, 153, 34, 0.1); border-color: #d29922; color: #e3b341; }
        .status-safe { background-color: rgba(63, 185, 80, 0.1); border-color: #3fb950; color: #7ee787; }
        .code { background-color: #010409; padding: 3px 6px; border-radius: 4px; font-family: ui-monospace, SFMono-Regular, Consolas, monospace; color: #79c0ff; font-size: 0.9em; }
    </style>
</head>
<body>
    <div class="container">
        <div class="header">
            <img src="https://raw.githubusercontent.com/null-rd/null_scan/refs/heads/main/Logo.png" alt="NullSec Labs Logo" class="logo">
            <h1>null_scan v11.0</h1>
            <div class="meta">Auditoria de Segurança Web | NullSec Labs</div>
            <div class="meta">Alvo: <strong>$URL_ORIGINAL</strong> | Data: $(date +"%d/%m/%Y %H:%M")</div>
        </div>
EOF

echo -e "${AZUL}[1/4] Verificando Headers (OWASP)...${SEM_COR}"
HEADERS=$(curl -s -I -A "Mozilla/5.0" "$URL_ORIGINAL")
echo "        <div class='card'><h2>1. Headers de Segurança</h2>" >> $REPORT

if echo "$HEADERS" | grep -qi "Content-Security-Policy"; then
    echo "            <div class='status status-safe'>✅ CSP presente.</div>" >> $REPORT
else
    echo -e "${VERMELHO}    [!] CSP Ausente.${SEM_COR}"
    echo "            <div class='status status-warning'>⚠️ Content-Security-Policy (CSP) ausente. Risco de XSS.</div>" >> $REPORT
fi

if echo "$HEADERS" | grep -qi "X-Frame-Options"; then
    echo "            <div class='status status-safe'>✅ X-Frame-Options presente.</div>" >> $REPORT
else
    echo -e "${VERMELHO}    [!] X-Frame-Options Ausente.${SEM_COR}"
    echo "            <div class='status status-danger'>🚨 X-Frame-Options ausente. Risco de Clickjacking.</div>" >> $REPORT
fi
echo "        </div>" >> $REPORT

echo -e "${AZUL}[2/4] Testando Injeção (SQLi)...${SEM_COR}"
RESP=$(curl -s -w "\n%{http_code}" -A "Mozilla/5.0" "${URL_ORIGINAL}'")
STATUS=$(echo "$RESP" | tail -n1)
BODY=$(echo "$RESP" | head -n -1)
echo "        <div class='card'><h2>2. Teste de Injeção</h2>" >> $REPORT

if [ "$STATUS" == "500" ] || echo "$BODY" | grep -qiE "sql syntax|mysql_fetch|warning.*mysql"; then
    echo -e "${VERMELHO}    [!] Possível SQLi detectada.${SEM_COR}"
    echo "            <div class='status status-danger'>🚨 Possível SQL Injection na URL. (Erro 500 ou erro MySQL).</div>" >> $REPORT
else
    echo "            <div class='status status-safe'>✅ Nenhum erro básico de SQL detectado.</div>" >> $REPORT
fi
echo "        </div>" >> $REPORT

echo -e "${AZUL}[3/4] Caçando arquivos expostos...${SEM_COR}"
echo "        <div class='card'><h2>3. Exposição de Arquivos</h2>" >> $REPORT
FILES=("/.env" "/wp-config.php" "/backup.sql" "/.git/config")
FOUND_FILE=0
for FILE in "${FILES[@]}"; do
    STATUS_FILE=$(curl -s -o /dev/null -w "%{http_code}" -A "Mozilla/5.0" "https://$TARGET$FILE")
    if [ "$STATUS_FILE" == "200" ]; then
        echo -e "${VERMELHO}    [!] Exposto: $FILE${SEM_COR}"
        echo "            <div class='status status-danger'>🚨 Arquivo exposto: <span class='code'>$FILE</span>.</div>" >> $REPORT
        FOUND_FILE=1
    fi
done
if [ "$FOUND_FILE" == "0" ]; then
    echo "            <div class='status status-safe'>✅ Nenhum arquivo sensível óbvio exposto.</div>" >> $REPORT
fi
echo "        </div>" >> $REPORT

echo -e "${AZUL}[4/4] Verificando Cookies...${SEM_COR}"
COOKIES=$(curl -s -I -A "Mozilla/5.0" "$URL_ORIGINAL" | grep -i "Set-Cookie")
echo "        <div class='card'><h2>4. Segurança de Cookies</h2>" >> $REPORT
if echo "$COOKIES" | grep -qi "HttpOnly"; then
    echo "            <div class='status status-safe'>✅ Cookie com flag HttpOnly.</div>" >> $REPORT
else
    echo "            <div class='status status-warning'>⚠️ Cookie sem flag HttpOnly. Risco de roubo de sessão.</div>" >> $REPORT
fi
echo "        </div>" >> $REPORT

cat << EOF >> $REPORT
        <div style="text-align: center; color: #8b949e; font-size: 0.85em; margin-top: 40px; border-top: 1px solid #30363d; padding-top: 20px;">
            <p><strong>null_scan v11.0</strong> | Desenvolvido por <strong>null_rd</strong></p>
            <p>© $(date +"%Y") NullSec Labs - Todos os direitos reservados.</p>
        </div>
    </div>
</body>
</html>
EOF

mkdir -p /sdcard/Download
cp $REPORT /sdcard/Download/

echo -e "\n${VERDE}[*] Auditoria concluída!${SEM_COR}"
echo -e "${AMARELO}[*] Relatório salvo em: /sdcard/Download/$REPORT${SEM_COR}"
