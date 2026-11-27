#!/bin/bash

# ==========================================
# null_scan v9.0 (Branded Edition)
# NullSec Labs
# ==========================================

VERMELHO='\033[0;31m'
VERDE='\033[0;32m'
AZUL='\033[0;36m'
AMARELO='\033[1;33m'
SEM_COR='\033[0m'

if [ -z "$1" ]; then 
    clear
    echo -e "${AZUL}==========================================${SEM_COR}"
    echo -e "${VERDE}     null_scan v9.0 (by NullSec Labs)     ${SEM_COR}"
    echo -e "${AZUL}==========================================${SEM_COR}"
    echo -e "${VERMELHO}[!] Erro: Digite o domínio alvo.${SEM_COR}"
    echo -e "Exemplo: ./null_scan.sh site.com.br"
    exit 1
fi

TARGET=$1
REPORT="relatorio_${TARGET}.html"
EVIDENCE="evidencias_${TARGET}"

# Cria a pasta de evidências
mkdir -p "$EVIDENCE"

clear
echo -e "${AZUL}====================================================${SEM_COR}"
echo -e "${VERDE}     _   _       _ _   ____                   ${SEM_COR}"
echo -e "${VERDE}    | \ | |_   _| | | / ___|  ___ __ _ _ __    ${SEM_COR}"
echo -e "${VERDE}    |  \| | | | | | | \___ \ / __/ _\` | '_ \   ${SEM_COR}"
echo -e "${VERDE}    | |\  | |_| | | |  ___) | (_| (_| | | | |  ${SEM_COR}"
echo -e "${VERDE}    |_| \_|\__,_|_|_| |____/ \___\__,_|_| |_|  ${SEM_COR}"
echo -e "${AZUL}====================================================${SEM_COR}"
echo -e "${AMARELO}[*] NullSec Labs - Auditoria de Segurança Web${SEM_COR}"
echo -e "[*] Alvo: $TARGET"
echo -e "[*] Iniciando varredura profunda...\n"

# AQUI ENTRA A SUA LOGO
# (Para não colocar um texto gigante de Base64 aqui, vou usar uma URL pública da sua imagem)
# Se você subir a imagem no GitHub, pode trocar a URL abaixo pela sua.
LOGO_URL="https://raw.githubusercontent.com/null-rd/null_scan/refs/heads/main/Logo.png"

# Inicia o HTML
cat << EOF > $REPORT
<!DOCTYPE html>
<html lang="pt-BR">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>null_scan v9.0 - $TARGET</title>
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
        .fix { font-size: 0.9em; color: #8b949e; margin-top: 10px; display: block; border-top: 1px dashed #30363d; padding-top: 10px; }
        .fix strong { color: #c9d1d9; }
    </style>
</head>
<body>
    <div class="container">
        <div class="header">
            <img src="$LOGO_URL" alt="NullSec Labs Logo" class="logo">
            <h1>null_scan v9.0</h1>
            <div class="meta">Auditoria de Segurança Web | NullSec Labs</div>
            <div class="meta">Alvo: <strong>$TARGET</strong> | Data: $(date +"%d/%m/%Y %H:%M")</div>
        </div>
EOF

# --- MÓDULO 1: Infraestrutura ---
SERVER=$(curl -s -I -A "Mozilla/5.0" "http://$TARGET" | grep -i "Server:" | cut -d' ' -f2- | tr -d '\r')
cat << EOF >> $REPORT
        <div class="card">
            <h2>🖥️ Infraestrutura</h2>
            <p><strong>Servidor Web:</strong> <span class="code">${SERVER:-Oculto/Não identificado}</span></p>
        </div>
EOF

# --- MÓDULO 2: Diretórios e Arquivos ---
cat << EOF >> $REPORT
        <div class="card">
            <h2>📂 Exposição de Arquivos</h2>
EOF

# Verifica o Index of na Raiz
RESP=$(curl -s -w "\n%{http_code}" -A "Mozilla/5.0" "http://$TARGET/")
STATUS=$(echo "$RESP" | tail -n1)
BODY=$(echo "$RESP" | head -n -1)

if [ "$STATUS" == "200" ] && echo "$BODY" | grep -qi "Index of"; then
    cat << EOF >> $REPORT
            <div class="status status-danger">⚠️ FALHA: Directory Listing (Index of) exposto na raiz.</div>
            <p>Qualquer pessoa pode visualizar a lista de arquivos e pastas do servidor.</p>
            <span class="fix"><strong>Como corrigir:</strong> Adicione a diretiva <code>Options -Indexes</code> no arquivo <code>.htaccess</code>.</span>
EOF
else
    cat << EOF >> $REPORT
            <div class="status status-safe">✅ A raiz do site não possui Directory Listing público.</div>
EOF
fi

# Verifica arquivos específicos
FILES=("/wp-config.php" "/.env" "/backup.sql")
for FILE in "${FILES[@]}"; do
    STATUS_FILE=$(curl -s -o /dev/null -w "%{http_code}" -A "Mozilla/5.0" "http://$TARGET$FILE")
    if [ "$STATUS_FILE" == "200" ]; then
        cat << EOF >> $REPORT
            <div class="status status-danger">🚨 CRÍTICO: Arquivo exposto encontrado: <span class="code">$FILE</span>.</div>
            <span class="fix"><strong>Como corrigir:</strong> Remova o arquivo do diretório público imediatamente.</span>
EOF
    fi
done
echo "        </div>" >> $REPORT

# --- MÓDULO 3: Robots.txt ---
cat << EOF >> $REPORT
        <div class="card">
            <h2>🤖 Diretórios Ocultos (robots.txt)</h2>
EOF

ROBOTS=$(curl -s "http://$TARGET/robots.txt")
if echo "$ROBOTS" | grep -qi "not found\|404\|<html"; then
    cat << EOF >> $REPORT
            <div class="status status-safe">✅ Arquivo robots.txt não encontrado ou protegido.</div>
EOF
else
    cat << EOF >> $REPORT
            <div class="status status-warning">⚠️ O robots.txt revela pastas internas.</div>
            <pre style="background:#010409; padding:15px; border-radius:6px; color:#7ee787; font-family:monospace; overflow-x:auto; font-size:0.85em;">$(echo "$ROBOTS" | head -n 15)</pre>
EOF
fi
echo "        </div>" >> $REPORT

# Finaliza HTML
cat << EOF >> $REPORT
        <div style="text-align: center; color: #8b949e; font-size: 0.85em; margin-top: 40px; border-top: 1px solid #30363d; padding-top: 20px;">
            <p><strong>null_scan v9.0</strong> | Desenvolvido por <strong>null_rd</strong></p>
            <p>© $(date +"%Y") NullSec Labs - Todos os direitos reservados.</p>
            <p>O uso desta ferramenta deve ser feito apenas com autorização legal.</p>
        </div>
    </div>
</body>
</html>
EOF

# --- AUTO-SAVE ---
mkdir -p /sdcard/Download
cp $REPORT /sdcard/Download/

echo -e "\n${VERDE}[*] Auditoria concluída com sucesso!${SEM_COR}"
echo -e "${AMARELO}[*] Relatório salvo em: /sdcard/Download/$REPORT${SEM_COR}"
