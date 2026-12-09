# Rebrand: Oil Find → Caburé

Decidido em 2026-12-07.

## Nome

- **Caburé**, uma pequena coruja brasileira (do tupi *kaburé*). Enxerga no escuro e acha o que está escondido.
- Escrita: "Caburé" (com acento) em tudo que o usuário vê; `cabure` (ASCII) no bundle id, na CLI, no repositório e em caminhos.
- CLI: `cabure` (sem o sufixo `-cli`).
- Critério cultural: só palavras de fauna e natureza de origem tupi já incorporadas ao português. Nada de divindades, termos sagrados ou nomes de etnias.
- Antes de publicar: checar a marca (Mac App Store, INPI/USPTO, domínios). Até lá, "Caburé" é nome de trabalho.
- Crédito: licença MIT original preservada (© Lin Zhihuang). Crédito no README e no About.

## Identificadores

| Uso | Bundle id |
|---|---|
| Build local (`make install`, self-signed) | `com.edgardmello.local.cabure` |
| Release oficial (assinado e notarizado) | `com.edgardmello.cabure` |

- Os dois podem ficar instalados lado a lado.
- Site do projeto: `cabure.edgardmello.com`.
- Repositório: `edgardmello/oil-find` → `edgardmello/cabure` (ao fim da Fase 1, com confirmação explícita).

## Identidade visual

- **Ícone**: cabeça de caburé de frente, geometrizada, com os olhos âmbar como ponto focal.
- **Estilo**: flat, vetorial e em camadas (fundo, cabeça, olhos), pronto para o Icon Composer / Liquid Glass do macOS 26.
- **Paleta**: crepúsculo, com azul-noite profundo e olhos âmbar/dourado; ferrugem como cor de apoio na plumagem.
- **Interface**: continua usando a cor de destaque do sistema (`controlAccentColor`). A marca fica no ícone, no README, no About e na tela de boas-vindas.
- **Wordmark**: SF Pro / SF Pro Rounded, sem fonte customizada.
- **Marca reduzida**: os dois olhos em versão monocromática (template image), usada na barra de menus, no favicon e no avatar do repositório.
- **Produção**: SVG em `Resources/icon-src/` (substitui o PNG e o prompt de IA); 2 a 3 variações para escolha; `.icns` para macOS 14+.

## Fases

**Fase 1 — o que o usuário vê**
- Nome exibido.
- Ícone.
- README.
- About e boas-vindas.
- Crédito ao projeto original.

**Fase 2 — identidade técnica** (subagentes em paralelo, no máximo 5 arquivos por bloco)
- Bundle id e os cerca de 30 identificadores derivados de `com.oiloil.find.*`.
- Migração única de UserDefaults e de `Application Support/Oil Find` → `Application Support/Caburé`, mantendo o original.
- Nova identidade de assinatura `Caburé Self-Signed` (o macOS vai pedir as permissões de novo, uma única vez).
- CLI `cabure`.
- Módulos Swift (`OilFind*` → `Cabure*`).
