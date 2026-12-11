<div align="center">
  <img src="https://raw.githubusercontent.com/null-rd/null_scan/refs/heads/main/Logo.png" alt="NullSec Labs Logo" width="200"/>
  <h1>🚀 null_scan v32.0</h1>
  <p><strong>Auditoria de Segurança Web Automatizada para Termux</strong></p>
  <p>Desenvolvido por <a href="https://linkedin.com/in/null-rd">null_rd</a> | Laboratórios NullSec</p>
</div>

---

## 📖 Sobre a Ferramenta
A **null_scan** é uma ferramenta CLI (linha de comando) desenvolvida em Bash, otimizada para rodar em dispositivos Android via **Termux** (sem necessidade de root). Ela foi criada para automatizar o reconhecimento inicial de vulnerabilidades em aplicações web, gerando um **Relatório de Auditoria Profissional** em HTML com Prova de Conceito (PoC) e instruções de correção.

## ⚡ Funcionalidades (v32.0)
- **Análise de Infraestrutura:** Identifica o servidor web (Apache, Nginx, LiteSpeed) e a tecnologia (WordPress, etc).
- **Headers de Segurança:** Verifica a ausência de `Content-Security-Policy` (CSP), `X-Frame-Options` (Clickjacking) e `Strict-Transport-Security` (HSTS), exibindo a **prova real** (os headers retornados pelo servidor).
- **Sessão e Cookies:** Testa cookies sem a flag `HttpOnly` e exibe o cookie vulnerável.
- **Testes de Injeção:** Verifica falhas básicas de **SQL Injection**, **XSS Refletido**, **Command Injection** e **LFI (Local File Inclusion)**.
- **CORS e Open Redirect:** Testa se o site aceita requisições de qualquer origem e se redireciona para sites externos.
- **Fuzzing de Diretórios:** Varre 30 caminhos comuns em busca de arquivos e pastas expostas (`.env`, `wp-config.php`, `backup.sql`, `/cpanel`, `/info.php`, etc). Retorna o status HTTP (200 ou 403).
- **Relatório HTML Automático:** Gera um dashboard visual moderno e responsivo, contendo o **Resumo Executivo**, o **Detalhamento das Vulnerabilidades** (com Impacto, Prova e Remediação) e a lista de **Testes Realizados** (Seguro/Vulnerável).

## ⚠️ Aviso Ético
Leia o nosso [Aviso Ético e Isenção de Responsabilidade completo aqui](SECURITY.md) antes de usar a ferramenta.

## 🛠️ Instalação e Uso

1. Clone o repositório:
```bash
git clone https://github.com/null-rd/null_scan.git
cd null_scan
