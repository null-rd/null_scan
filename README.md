<div align="center">
  <img src="https://raw.githubusercontent.com/null-rd/null_scan/refs/heads/main/Logo.png" alt="NullSec Labs Logo" width="200"/>
  <h1>🚀 null_scan v19.0</h1>
  <p><strong>Auditoria de Segurança Web Automatizada para Termux</strong></p>
  <p>Desenvolvido por <a href="https://linkedin.com/in/null-rd">null_rd</a> | NullSec Labs</p>
</div>

---

## 📖 Sobre a Ferramenta
A **null_scan** é uma ferramenta CLI (linha de comando) desenvolvida em Bash, otimizada para rodar em dispositivos Android via **Termux** (sem necessidade de root). Ela foi criada para automatizar o reconhecimento inicial de vulnerabilidades em aplicações web, gerando um **Relatório de Auditoria Profissional** em HTML com Prova de Conceito (PoC).

## ⚡ Funcionalidades
- **Análise de Infraestrutura:** Identifica o servidor web, IP e Tecnologia (WordPress, etc).
- **Headers de Segurança:** Verifica a ausência de `Content-Security-Policy` (CSP) e `X-Frame-Options` (Clickjacking), exibindo a **prova real** (os headers retornados pelo servidor).
- **Sessão e Cookies:** Testa cookies sem a flag `HttpOnly` e exibe o cookie vulnerável.
- **Testes de Injeção:** Verifica falhas básicas de **SQL Injection**, **XSS Refletido** e **Command Injection**.
- **Fuzzing de Diretórios:** Varre 30 caminhos comuns em busca de arquivos e pastas expostos (`.env`, `wp-config.php`, `backup.sql`, `/cpanel`, `/info.php`, etc). Retorna status HTTP (200 ou 403).
- **Relatório HTML Automático:** Gera um dashboard visual moderno e responsivo, contendo o **Resumo Executivo**, o **Impacto** de cada falha e as instruções de **Remediação** (como corrigir).

## ⚠️ Aviso Ético
Leia o nosso [Aviso Ético e Isenção de Responsabilidade completo aqui](SECURITY.md) antes de usar a ferramenta.

## 🛠️ Instalação e Uso

1. Clone o repositório:
```bash
git clone https://github.com/null-rd/null_scan.git
cd null_scan
