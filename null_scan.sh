#!/bin/bash

# ==========================================
# null_scan v11.2 (Complete Edition)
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
    echo -e "${VERDE}     null_scan v11.2 (by NullSec Labs)             ${SEM_COR}"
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
echo -e "${VERDE}     null_scan v11.2 (by NullSec Labs)             ${SEM_COR}"
echo -e "${AZUL}====================================================${SEM_COR}"
echo -e "${AMARELO}[*] Alvo: $URL_ORIGINAL${SEM_COR}\n"

HEADERS_RAW=$(curl -s -I -A "Mozilla/5.0" "$URL_ORIGINAL")

cat << EOF > $REPORT
<!DOCTYPE html>
<html lang="pt-BR">
<head>
    <meta charset="UTF-8">
    <title>null_scan v11.2 - $TARGET</title>
    <style>
        body { font-family: 'Segoe UI', sans-serif; background-color: #0d1117; color: #c9d1d9; padding: 20px; line-height: 1.6; }
        .container { max-width: 800px; margin: 0 auto; }
        .header { text-align: center; padding: 30px; border-bottom: 2px solid #30363d; margin-bottom: 30px; }
        .logo { max-width: 150px; border-radius: 50%; }
        h1 { color: #58a6ff; margin: 10px 0; }
        .card { background-color: #161b22; border: 1px solid #30363d; border-radius: 8px; padding: 20px; margin-bottom: 20px; }
        h2 { color: #c9d1d9; border-bottom: 1px solid #30363d; padding-bottom: 10px; }
        .status-danger { background: rgba(248, 81, 73, 0.1); border-left: 4px solid #f85149; padding: 12px; margin: 10px 0; color: #ff7b72; }
        .status-warning { background: rgba(210, 153, 34, 0.1); border-left: 4px solid #d29922; padding: 12px; margin: 10px 0; color: #e3b341; }
        .status-safe { background: rgba(63, 185, 80, 0.1); border-left: 4px solid #3fb950; padding: 12px; margin: 10px 0; color: #7ee787; }
        .code-block { background-color: #010409; padding: 15px; border-radius: 6px; font-family: monospace; color: #7ee787; overflow-x: auto; font-size: 0.85em; border: 1px solid #30363d; margin-top: 10px; }
    </style>
</head>
<body>
    <div class="container">
        <div class="header">
            <img src="https://raw.githubusercontent.com/null-rd/null_scan/refs/heads/main/Logo.png" class="logo">
            <h1>null_scan v11.2</h1>
            <p>Alvo: <strong>$URL_ORIGINAL</strong> | Data: $(date +"%d/%m/%Y %H:%M")</p>
        </div>

        <div class="card">
            <h2>1. Headers de Segurança</h2>
EOF

if echo "$HEADERS_RAW" | grep -qi "Content-Security-Policy"; then
    echo "<div class='status-safe'>✅ CSP presente.</div>" >> $REPORT
else
    echo "<div class='status-warning'>⚠️ Content-Security-Policy (CSP) ausente. Risco de XSS.</div>" >> $REPORT
    echo "<p><strong>Prova (Headers):</strong></p>" >> $REPORT
    echo "<div class='code-block'>$(echo "$HEADERS_RAW" | tr -d '\r')</div>" >> $REPORT
fi

if echo "$HEADERS_RAW" | grep -qi "X-Frame-Options"; then
    echo "<div class='status-safe'>✅ X-Frame-Options presente.</div>" >> $REPORT
else
    echo "<div class='status-danger'>🚨 X-Frame-Options ausente. Risco de Clickjacking.</div>" >> $REPORT
fi

COOKIES=$(echo "$HEADERS_RAW" | grep -i "Set-Cookie")
if [ -n "$COOKIES" ]; then
    if echo "$COOKIES" | grep -qi "HttpOnly"; then
        echo "<div class='status-safe'>✅ Cookie com flag HttpOnly.</div>" >> $REPORT
    else
        echo "<div class='status-warning'>⚠️ Cookie sem flag HttpOnly. Risco de roubo de sessão.</div>" >> $REPORT
        echo "<p><strong>Prova (Cookie):</strong></p>" >> $REPORT
        echo "<div class='code-block'>$(echo "$COOKIES" | tr -d '\r')</div>" >> $REPORT
    fi
else
    echo "<div class='status-safe'>✅ Nenhum cookie inseguro na resposta inicial.</div>" >> $REPORT
fi
echo "</div>" >> $REPORT

echo -e "${AZUL}[2/4] Testando Injeção (SQLi)...${SEM_COR}"
RESP=$(curl -s -w "\n%{http_code}" -A "Mozilla/5.0" "${URL_ORIGINAL}'")
STATUS=$(echo "$RESP" | tail -n1)
BODY=$(echo "$RESP" | head -n -1)
echo "<div class='card'><h2>2. Teste de Injeção</h2>" >> $REPORT

if [ "$STATUS" == "500" ] || echo "$BODY" | grep -qiE "sql syntax|mysql_fetch|warning.*mysql"; then
    echo "<div class='status-danger'>🚨 Possível SQL Injection detectada!</div>" >> $REPORT
    echo "<p><strong>Prova (Erro retornado):</strong></p>" >> $REPORT
    echo "<div class='code-block'>$(echo "$BODY" | grep -iE "sql syntax|mysql_fetch|warning" | head -n 3)</div>" >> $REPORT
else
    echo "<div class='status-safe'>✅ Nenhum erro básico de SQL detectado.</div>" >> $REPORT
fi
echo "</div>" >> $REPORT

echo -e "${AZUL}[3/4] Caçando arquivos expostos...${SEM_COR}"
echo "<div class='card'><h2>3. Exposição de Arquivos</h2>" >> $REPORT
FILES=("/.env" "/wp-config.php" "/backup.sql" "/.git/config")
FOUND_FILE=0
for FILE in "${FILES[@]}"; do
    STATUS_FILE=$(curl -s -o /dev/null -w "%{http_code}" -A "Mozilla/5.0" "https://$TARGET$FILE")
    if [ "$STATUS_FILE" == "200" ]; then
        echo -e "${VERMELHO}    [!] Exposto: $FILE${SEM_COR}"
        echo "<div class='status-danger'>🚨 Arquivo exposto: <span class='code'>$FILE</span>.</div>" >> $REPORT
        FOUND_FILE=1
    fi
done
if [ "$FOUND_FILE" == "0" ]; then
    echo "<div class='status-safe'>✅ Nenhum arquivo sensível óbvio exposto.</div>" >> $REPORT
fi
echo "</div>" >> $REPORT

cat << EOF >> $REPORT
        <div style="text-align: center; color: #8b949e; margin-top: 40px; border-top: 1px solid #30363d; padding-top: 20px;">
            <p><strong>null_scan v11.2</strong> | Desenvolvido por null_rd (NullSec Labs)</p>
        </div>
    </div>
</body>
</html>
EOF

mkdir -p /sdcard/Download
cp $REPORT /sdcard/Download/

echo -e "\n${VERDE}[*] Relatório salvo em: /sdcard/Download/$REPORT${SEM_COR}"
