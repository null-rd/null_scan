<div align="center">
  <img src="https://raw.githubusercontent.com/null-rd/null_scan/refs/heads/main/Logo.png" alt="NullSec Labs Logo" width="200"/>
  <h1>🚀 null_scan v35.0</h1>
  <p><strong>Auditoria de Segurança Web Automatizada para Termux</strong></p>
  <p>Desenvolvido por <a href="https://linkedin.com/in/null-rd">null_rd</a> | NullSec Labs</p>
</div>

> 📖 **Artigo completo:** [null_scan: auditoria de segurança web automatizada no Termux](https://null-rd.github.io/null-scan.html) — o que a ferramenta faz, como instalar e como usar, no site oficial da NullSec Labs: https://null-rd.github.io

---

## 📖 Sobre a Ferramenta
A **null_scan** é uma ferramenta CLI em Bash, otimizada para rodar em Android via **Termux** (sem root). Ela automatiza o reconhecimento e a auditoria de vulnerabilidades web, gerando relatórios em **HTML, JSON e Markdown** com Prova de Conceito (PoC), Nota de Segurança (0-100) e instruções de correção.

## ⚡ Funcionalidades (v35.0)
- **Correção de Falsos Positivos:** Baseline com arquivo fake (`/nsc_fake_RANDOM.txt`) para detectar Soft 404; XSS com payloads reais (`"><svg/onload=...>`); Open Redirect com `--max-redirs 0` e validação de `Location:`; Host Header Injection com contexto.
- **Crawler Inteligente:** Lê `sitemap.xml`, `robots.txt` e links da homepage (limite de 40 URLs), com strip e codificação de espaços.
- **Fingerprint de CMS:** Detecta OpenCart/vQmod (`/vqmod/`, `index.php?route=common/home`), WordPress, Joomla, Drupal e Shopify.
- **CVEs Contextuais:** Alerta para PHP 5.x/7.0–7.4 EOL, Apache 2.2/2.4 antigo e OpenSSL 1.0/1.1 antigo.
- **Extração de `.DS_Store`:** Usa `strings` e parser Python (`ds-store`) para extrair nomes de arquivos vazados.
- **SQL Injection Multi-DBMS:** Testa MySQL (`SLEEP(5)`), PostgreSQL (`pg_sleep(5)`) e MSSQL (`WAITFOR DELAY`).
- **XSS Multi-Contexto:** Testa `"><svg/onload=...>` e `'><img src=x onerror=...>` (e verifica se o payload volta cru, sem escape HTML).
- **LFI com Wrapper:** Testa `php://filter/convert.base64-encode/resource=index.php`.
- **Subdomínios Comuns:** Testa `admin`, `dev`, `staging`, `api`, `mail`, `vpn`, `test`, `beta`, `backup`, `git`, `db`, `portal`.
- **Análise de JavaScript:** Lê até 10 arquivos `.js` e procura `api_key`, `firebase`, `stripe`, `recaptcha`, `google maps`.
- **Fuzzing Expandido:** Testa `actuator/env`, `server-status`, `server-info`, `debug`, `console`, `system/`, `download/`, `vqmod/xml/`, `vqmod/logs/error.log`.
- **Exportação Multi-Formato:** Gera `relatorio_v35_<alvo>.html`, `.json` e `.md`.
- **Opção `--delay N`:** Pausa entre requisições para evitar bloqueio de WAF em rede móvel.
- **Relatório HTML Dark:** Dashboard com Score ponderado (Crítica -15, Alta -10, Média -5, Baixa -2), severidade, impacto, prova e como corrigir.

## ⚠️ Aviso Ético
Leia o nosso [Aviso Ético e Isenção de Responsabilidade completo aqui](SECURITY.md) antes de usar a ferramenta.

## 🛠️ Instalação e Uso

1. Clone o repositório:
```bash
git clone https://github.com/null-rd/null_scan.git
cd null_scan
