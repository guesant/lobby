<!--
SPDX-FileCopyrightText: 2026 Gabriel R. Antunes
SPDX-License-Identifier: GPL-3.0-or-later
-->

# Lobby

Aplicação Yii3 com Bootstrap 5 e PostgreSQL. O ambiente local roda em uma VM Lima.

## Requisitos

<!-- markdownlint-disable MD013 -->

| Ferramenta | Versão esperada                | Para que serve                       | Como é usada                   | Links                                                              |
| ---------- | ------------------------------ | ------------------------------------ | ------------------------------ | ------------------------------------------------------------------ |
| Git        | 2.x                            | Controle de versões.                 | Clone, branches e commits.     | [Site][git-site] · [GitHub][git-gh] · [Instalação][git-install]    |
| Lima       | 2.x                            | Isola o ambiente de desenvolvimento. | Cria a VM a partir de um YAML. | [Site][lima-site] · [GitHub][lima-gh] · [Instalação][lima-install] |
| QEMU       | 6.2+ no Linux, 8.2.1+ no macOS | Executa a VM.                        | A Lima usa o backend QEMU.     | [Site][qemu-site] · [GitHub][qemu-gh] · [Instalação][qemu-install] |

<!-- markdownlint-enable MD013 -->

[git-site]: https://git-scm.com/
[git-gh]: https://github.com/git/git
[git-install]: https://git-scm.com/install
[lima-site]: https://lima-vm.io/
[lima-gh]: https://github.com/lima-vm/lima
[lima-install]: https://lima-vm.io/docs/installation/
[qemu-site]: https://www.qemu.org/
[qemu-gh]: https://github.com/qemu/qemu
[qemu-install]: https://www.qemu.org/download/

Versões do QEMU recomendadas pela [documentação da Lima][lima-qemu].

[lima-qemu]: https://lima-vm.io/docs/config/vmtype/qemu/

O Moon é instalado pelo Mise dentro da VM na primeira execução de uma tarefa.

As definições do Moon ficam em `.config/moon/` e a configuração do Lima
em `.config/lima/`. No host, `tatu tasks` inicia a VM quando necessário.
Dentro da VM e no GitHub Actions, o comando roda as tarefas diretamente.
O Lima instala os pacotes Debian da VM. O runner usa as ferramentas da
própria imagem e compartilha com a VM o instalador do Mise em
`.config/lima/provision/mise.sh`.

A imagem e os arquivos do Compose ficam em `src/container/`. O executável
usado pelos scripts e pelo Makefile é definido por `CONTAINER_RUNTIME`
em `.config/lima/toolchain.env`.

## Primeira vez

```bash
git clone https://github.com/guesant/lobby.git
cd lobby
./tatu vm setup
```

## No dia a dia

Suba o Yii3 e o PostgreSQL e abra [localhost:8080](http://localhost:8080).

```bash
./tatu tasks run
```

```bash
./tatu tasks test      # Executa os testes
./tatu tasks check     # Executa as verificações do projeto
./tatu tasks code lint check # Roda os linters
./tatu tasks code format fix # Corrige a formatação
./tatu tasks stop      # Para os serviços e preserva os dados
./tatu vm stop         # Desliga a VM
./tatu tasks --help    # Lista as tarefas
./tatu vm --help       # Lista os comandos da VM
```

## Ativação opcional

Na raiz do clone, execute a linha do seu shell uma vez por sessão.

```bash
# Bash
source <(./tatu tasks activate bash)

# Zsh
source <(./tatu tasks activate zsh)
```

```fish
./tatu tasks activate fish | source
```

Depois, use `tatu tasks run` ou `tatu vm shell` de qualquer diretório.
Pressione Tab para completar o grupo, o módulo e o nome da tarefa.

O comando `activate` imprime o código de ativação. O `source` aplica o
`PATH` e o autocomplete no shell atual. Para ativar em toda nova sessão,
coloque a linha correspondente na configuração do seu shell e use o caminho
absoluto para `tatu`.

## Atualizações de dependências

O workflow do Renovate usa o arquivo [de configuração](.github/renovate.json).

O Renovate verifica os resultados do CI nas execuções seguintes à abertura do
PR e faz o merge automático de atualizações menores e de correção quando a
branch está atualizada e os checks passam.
