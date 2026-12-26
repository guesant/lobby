<!--
SPDX-FileCopyrightText: 2026 Gabriel R. Antunes
SPDX-License-Identifier: GPL-3.0-or-later
-->

# Webpage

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
git clone https://github.com/guesant/webpage.git
cd webpage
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

### Versão do PHP

O estágio `base` de `src/container/Containerfile` define a imagem PHP
com versão completa e digest. Desenvolvimento, produção e a toolchain
de CI derivam dessa mesma imagem. O requisito exato em
`src/composer.json` é o espelho necessário para o Composer, e o Rector
infere a versão desse requisito.

O Renovate atualiza apenas a imagem para mudar a versão do PHP. Um comando
pós-atualização sincroniza o requisito exato do Composer e regenera o lockfile
com o PHP selecionado. Primeiro tenta manter todas as versões bloqueadas.
Se houver conflito de resolução, tenta novamente com mudanças mínimas e
restrições temporárias que impedem aumentos de major e downgrades de
pacotes já bloqueados, inclusive transitivos e de desenvolvimento.
O manifesto não tem suas restrições de bibliotecas ampliadas. Se não houver
uma solução compatível, o sincronizador restaura os arquivos e falha.
O CI valida as extensões reais da imagem e rejeita qualquer divergência.
As bibliotecas PHP continuam recebendo atualizações pelo gerenciador nativo
do Composer, com mudanças mínimas e resolução conjunta de dependências.
Renovate propõe séries intermediárias independentes, inclusive incompatíveis,
sem aguardar aprovação do CI para abrir o PR. As branches são reavaliadas
quando ficam atrás da branch base. Os limites de criação de PRs continuam
aplicáveis. Atualizações do PHP e majors explícitas exigem revisão manual.

O Composer 2.11 aplica o cooldown de sete dias. O Asset Packagist não é
obrigado a fornecer data de publicação, por isso o CI bloqueia versões novas
ou alteradas sem data verificável nos PRs do Renovate. Também bloqueia
downgrades e majors incidentais, inclusive na manutenção do lockfile.
Majors diretas com requisito alterado e sem mudança do PHP podem ser
revisadas manualmente. Migrações que exigem outras majors ou metadados
indisponíveis devem ser avaliadas em uma branch manual. O CI continua
validando todos os requisitos reais de plataforma, sem exceção para PHP.
A resolução auxiliar ignora apenas extensões e bibliotecas de sistema.

```bash
./tatu tasks php-version-check
```

Essa tarefa valida a versão declarada, o lockfile, o PHP CLI, o PHP
embarcado no FrankenPHP e os requisitos reais de plataforma. Não aceita
outra versão de patch, nem uma faixa de versões do PHP.
