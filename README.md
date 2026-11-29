<div align="center">
  <img src="https://raw.githubusercontent.com/null-rd/null_scan/refs/heads/main/Logo.png" alt="NullSec Labs Logo" width="200"/>
  <h1>🚀 null_scan v19.0</h1>
  <p><strong>Auditoria de Segurança Web Automatizada para Termux</strong></p>
  <p>Desenvolvido por <a href="https://linkedin.com/in/null-rd">null_rd</a> | NullSec Labs</p>
</div>

---

## 📖 Sobre a Ferramenta
A **null_scan** é uma ferramenta CLI (linha de comando) desenvolvida em Bash, otimizada para rodar em dispositivos Android via **Termux** (sem necessidade de root). Ela foi criada para automatizar o reconhecimento inicial de vulnerabilidades em aplicações web, gerando um **Relatório de Auditoria Profissional** em HTML.

## ⚡ Funcionalidades
- **Análise de Infraestrutura:** Identifica o servidor web (Apache, Nginx, LiteSpeed).
- **Detecção de Directory Listing:** Encontra pastas expostas (Index of) que permitem listagem de arquivos.
- **Caça a Arquivos Sensíveis:** Verifica a exposição de arquivos críticos como `wp-config.php`, `.env`, `backup.sql` e `.git/config`.
- **Análise de robots.txt:** Identifica diretórios "ocultos" que o administrador tenta esconder dos buscadores.
- **Relatório HTML Automático:** Gera um dashboard visual moderno, contendo o impacto da falha e as instruções de remediação (como corrigir).

## ⚠️ Aviso Ético
Leia o nosso [Aviso Ético e Isenção de Responsabilidade completo aqui](SECURITY.md) antes de usar a ferramenta.

## 🛠️ Instalação e Uso

1. Clone o repositório:
```bash
git clone https://github.com/null-rd/null_scan.git
cd null_scan
