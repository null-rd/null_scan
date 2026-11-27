# 🛡️ Relatório de Auditoria - scanme.nmap.org
**Data:** Fri Nov 27 13:20:08 -04 2026
**Ferramenta:** null_scan v3.0 (NullSec Labs)
**Pesquisador:** null_rd
---
## 1. Informações da Infraestrutura
- **Servidor:** `Server: Apache/2.4.7 (Ubuntu)`
- **WAF:** Não detectado (Risco de exposição direta)
## 2. Vulnerabilidades de Directory Listing
### ⚠️ Falha Encontrada em: `/images/`
- **Status:** Vulnerável (HTTP 200)
- **Impacto:** Um atacante pode listar e baixar arquivos sensíveis desta pasta.
- **Como corrigir:** Adicione a diretiva `Options -Indexes` no arquivo `.htaccess`.
## 3. Exposição de Arquivos Sensíveis
- Nenhum arquivo sensível exposto.
