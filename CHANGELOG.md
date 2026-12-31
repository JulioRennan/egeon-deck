# Changelog

Todas as mudanças notáveis do Egeon Deck ficam neste arquivo.

O formato segue o [Keep a Changelog 1.1.0](https://keepachangelog.com/pt-BR/1.1.0/),
e o projeto adota o [Versionamento Semântico 2.0.0](https://semver.org/lang/pt-BR/).
O porquê de cada decisão está nos ADRs de [`docs/01-decisoes.md`](docs/01-decisoes.md),
citados entre parênteses.

## [Unreleased]

### Adicionado

- O **Duo**, um maestro acima das bancadas. Você pede na conversa, ele abre a bancada, combina com o maestro dela a lista do que tem de ficar pronto, acompanha, manda conferir e só chama você para decidir ou aprovar o merge. Pedidos que não dependem um do outro andam juntos, cada um na sua bancada e na sua branch, até 3 trabalhando ao mesmo tempo, número que você muda ou tira; quem fica na fila diz por quê, e "para tudo" para na hora. Por enquanto só com o Claude Code e com o Egeon aberto (decisões 147 e 153).
- O Duo cuida também de bancadas que já existem: deixe uma com ele, parada ou trabalhando, e depois ela fica em espera até o próximo pedido, sem gastar nada (decisão 153).
- O Duo vê todas as bancadas dos projetos dele, as suas e as dele, e dar um workspace inteiro inclui os projetos que entrarem depois. Ele diz o que está rolando em cada uma, manda recado a qualquer agente e conta o que voltou, responde por você uma permissão, para, reinicia e muda agentes. Nas suas, só quando você pede; apagar uma bancada sua e pôr trabalho na principal, só no seu clique (decisão 154).
- Diga "está bom" e o Duo fecha a tarefa, mesmo com item sem conferir. A tarefa sai da branch principal de verdade, a do servidor quando há um, e só conta como feita quando o git mostra que voltou para lá: quem leva é a bancada, do jeito do projeto, depois do seu sim (decisão 155).
- Tarefa do Duo que entrou na branch principal apaga a bancada que nasceu com ela, com a pasta e a branch daqui. Se sobrou nela algo que não está na principal, ela fica e o Duo diz o quê; a que você deixou com ele volta a esperar (decisão 158).
- Tenha quantos Duos quiser, cada um com nome, rosto, projetos, memória, rotinas e conta próprios. "Ver todos", no menu, mostra o que cada um está fazendo e o que espera você. Cada projeto tem um Duo só (decisão 159).
- A tela do Duo: a conversa e, ao lado, as tarefas, separadas por dia, as bancadas, as rotinas e a memória. Cada tarefa mostra a bancada em miniatura, como nos templates, e abre a lista item a item, com a prova de cada um. No menu, ele mostra as bancadas em que trabalha e quantas coisas esperam você; o ⌘J leva até ele (decisões 147, 148 e 158).
- A tarefa do Duo mostra o item em que a bancada está agora, sem abrir a lista, no computador e no celular. Com a bancada parada, ela diz por quê: espera o Duo, espera uma resposta ou só parou. O item reprovado na conferência volta para "a fazer", com o motivo, até a bancada o retomar (decisão 169).
- Design, plano, pesquisa e protótipo pedidos ao Duo se concluem sem merge: conferidos, contam como feitos, ninguém pede o seu sim, e o resultado abre depois pelo histórico, no computador e no celular, mesmo se a bancada foi removida. Quer na principal? É só pedir. O que muda o app continua esperando o seu sim (decisão 170).
- "Ver o resultado" abre o que o Duo fez, a página ou o arquivo, ao lado da conversa, com até 5 pontos para você conferir, se quiser, antes de aprovar (decisão 157).
- O Duo guarda na memória o que você pede para sempre e avisa na hora, com "Desfazer". A mesma lista está na aba Memória e na configuração (decisão 160).
- Configuração do Duo, na engrenagem da conversa: nome, rosto, projetos, modelo, conta, jeito de falar, quantas bancadas trabalham ao mesmo tempo e a memória. Vale na hora, sem Salvar (decisão 162).
- Mande fotos ao Duo: cole, solte na conversa ou escolha pelo clipe (decisão 154).
- Na bancada que o Duo toca, uma faixa diz a tarefa e tem "Assumir". Você mexe à vontade e depois devolve, ou manda direto para a conferência (decisão 147).
- O Duo avisa a cada mensagem nova quando a conversa dele não está na sua frente, com o app em segundo plano ou em outra tela. A notificação mostra o começo da mensagem, diz "precisa de você" quando ele espera uma resposta e, no clique, abre a conversa. Limites conhecidos: no Windows ainda não há notificação do sistema, só o som quando ele precisa de você; e, depois de reiniciar o app, abrir a conversa não tira da central os avisos de antes (decisão 151).
- Rotinas do Duo: numa hora marcada ou de tempos em tempos, ele olha as bancadas ou as issues e PRs do projeto e avisa, sugere uma tarefa ou a abre. Dá para testar antes de criar, e nenhuma para o que ele está fazendo (decisão 147).
- O Duo tem 24 rostos só dele, 16 criaturas e 8 bichinhos, e mostra no rosto o que está fazendo: parado, ouvindo, pensando, falando, trabalhando, esperando você ou com problema. Cada bicho tem a sua mania: o dragão espirra fogo, o unicórnio soluça arco-íris (decisões 140, 149 e 156).
- Acesso remoto: use o Egeon do computador pelo celular, de qualquer rede. Em Configurações › Acesso remoto, ligue, aponte a câmera do celular para o código e confirme no computador. Dá para ver as bancadas, com as que esperam você no topo, conversar com os agentes, responder permissões e perguntas, organizar a fila, ver o canvas e o terminal, criar bancadas e componentes, equipar skills e acompanhar o consumo e os processos. O que trafega vai cifrado entre os dois, e revogar um aparelho o derruba na hora. Por enquanto pede um relay próprio, e o app do celular ainda não está nas lojas (decisões 137 e 138).
- Acesso remoto: a bancada no celular ganhou a **Prévia**, com uma aba para cada coisa que os agentes abriram no computador e quem está mexendo nela; o × da aba a fecha nos dois. O documento vem em letra de celular e acompanha a escrita, com o índice "Neste documento" e tela cheia, que também entra ao deitar o aparelho. Na conversa, um aviso diz o que foi aberto e leva até lá (decisão 152).
- Acesso remoto: o **Duo** no celular. A aba Duos mostra todos e o que espera você; em cada um dá para conversar, responder, acompanhar as tarefas, abrir o resultado funcionando, marcar o que conferiu e aprovar o merge. No Início, o pedido do Duo vem primeiro, e na bancada que ele toca dá para assumir e devolver. Criar e configurar um Duo ainda é só no computador (decisão 167).
- Acesso remoto: comente o documento pela Prévia do celular. Segure o dedo no texto para escolher um trecho e, na folha que sobe, comente, cite na conversa ou copie. O comentário vai na hora ou se junta a outros numa revisão, para o agente que você escolher (decisão 163).
- Acesso remoto: a página web que o agente abriu, do `localhost` ou de um `.html` do projeto, também abre na Prévia do celular. Toque em "Escolher elemento", depois num botão ou texto da página, e cite-o na conversa ou mande direto para o agente. Dá para recarregar, ver na largura do computador, ler os erros do console e trocar o endereço; ela se recarrega quando um agente salva. O celular só alcança as portas do computador enquanto a página está aberta (decisão 165).
- Dê um nome a cada celular conectado, em Configurações › Acesso remoto. O mesmo celular pareado de novo troca a conexão antiga e mantém o nome, em vez de somar outra (decisão 146).
- Com um celular conectado, um ícone no topo diz qual é e deixa desconectá-lo (decisão 138).
- Modo voz. Com o campo vazio, o botão azul da barra de mensagem abre uma conversa falada com o agente (decisão 136): a esfera mostra de quem é a vez, ele escuta, responde em voz alta, já enquanto escreve, e volta a escutar, até você encerrar. Falar por cima faz ele se calar, com fone ou na caixa de som. Dá para digitar no meio, desligar o microfone e, no "+", escolher entre a voz feminina e a masculina.
- Ditar a mensagem. Clique no microfone, fale à vontade e clique de novo: o texto entra no campo a cada pausa, para você revisar e enviar. Vale para qualquer agente, para todos e para a fila; onde ele existe, substitui o de segurar, que é do Claude.
- A conversa com o Duo tem voz, como a do chat. Dite no campo ou, com ele vazio, abra a conversa falada: ele escuta, responde em voz alta e pode ser interrompido, posto no mudo e encerrado, com a voz que você escolher. Abrir a conversa com ele encerra a com um agente, e vice-versa (decisão 150).
- "Voz", nas Configurações, e "Corrigir pronúncia…", no menu da conversa por voz: quando a voz errar uma palavra, escreva como ela soa, ouça as duas, sem e com a correção, e guarde. No chat, basta selecionar a palavra e clicar em "Corrigir pronúncia". Já vem com alguns termos, como "cache" e "JSON"; vale para todos os agentes, e só na fala (decisão 136). Com "Agentes podem corrigir", que já vem ligado, basta pedir a um agente, por voz ou no chat, e ele corrige com o `egeon pronounce`.
- "IA do Egeon", nas Configurações: escolha o CLI, a conta e o modelo que o Egeon usa para tarefas pequenas, como dar nome às bancadas. Sem escolher, vale o CLI que você mais usa, com o modelo leve dele (decisão 133).
- O agente que ficou com o nome do CLI ("claude", "claude-2") ganha um nome pelo que você pede a ele, revisto conforme o trabalho anda, no card, no chat, no "Ir para…" e nos avisos. "Nomear automaticamente" no ⋯ do terminal liga e desliga; o nome que você deu fica como está (decisão 134).
- "Nomear automaticamente" no menu da bancada liga o nome automático em qualquer uma, e já a nomeia pelo que foi feito nela (decisão 133).
- Um botão no pé do trilho reúne o que é do app inteiro: quanto cada conta do Claude já usou da janela de 5 horas e quando ela renova, as Configurações, os Processos e a atualização. Clicando numa conta, aparece também a semana. Com a barra lateral aberta, o botão mostra a conta e o número dela; fechada, ganha um ponto quando uma conta está perto do fim, e um aviso conta quando a semana passa de 80%. Os números se atualizam a cada resposta de um agente do Claude aberto no Egeon. Ainda não funciona no Windows (decisões 132 e 135).
- Janela de Configurações (⌘,): os provedores cadastrados, com a chave do aviso da semana, a IA do Egeon, a atualização automática e a limpeza de processos órfãos (decisão 135).
- A conta do Claude que não informa limite, como a de chave de API, mostra no menu quanto gastou hoje e, no detalhe, os últimos 7 dias em barras e o total de 30; ela se destaca quando o dia passa do dobro do seu normal. O valor é estimado, e inclui o que você usou fora do Egeon (decisão 135).
- O agente interrompido volta a trabalhar sozinho: se o Egeon fechou, caiu ou foi reinstalado no meio de um turno, ou o terminal reiniciou, ele continua de onde parou sem você mandar mensagem, também nas bancadas que não estão na tela. O que você parou com Esc fica parado (decisão 129).
- O agente que cai sozinho com o Egeon aberto sobe de novo e continua o trabalho, sem você clicar no ↻. Se cair três vezes seguidas sem terminar um turno, para. O que você encerrou na janela Processos ou fechou no próprio CLI fica como está (decisão 131).
- Quem bate no limite de uso segue tentando até a janela de 5 horas passar, em vez de desistir em 42 minutos; em erro passageiro da API, insiste por quase uma hora (decisão 129).
- O maestro escolhe o personagem, a cor e a descrição de cada agente que cria, pelo papel dele, em vez de saírem sorteados; trocar só isso não reinicia ninguém. O `egeon avatars` lista os personagens e as cores (decisão 128).
- Ao criar uma bancada você pode dar um nome a ela, escolher de que branch a worktree sai e partir de um template, tudo na mesma janela (decisão 112).
- Deixe em branco o nome da bancada nova e a IA dá um pelo seu primeiro prompt, também quando ela nasce numa worktree; até lá, ela usa o nome da branch, e fica com ele se a IA não conseguir dar um (decisões 77 e 112).
- A janela da bancada nova avisa antes: se a branch já existe, a worktree abre nela e um botão oferece um nome livre; se há uma worktree dela no disco sem bancada, a bancada abre naquela pasta; se ela está em uso, só dá para criar com outro nome; se o repositório tem alterações sem commit, lembra que elas não vão para a worktree; e se já há bancadas na pasta do projeto, diz quantas (decisão 112).
- No formulário do agente dá para escolher o avatar dele, entre 48, e escrever uma descrição curta, que aparece ao lado do nome no card. Os dois vão junto quando ele vira componente, e o terminal criado do componente já nasce com eles (decisão 115).
- Ao escolher o avatar dá para escolher também a cor do agente, entre as 12 de identidade. Ela pinta o fundo do retrato e o nome no card, nos componentes e nos templates, e vai junto para o componente (decisão 115).
- Cada componente na barra lateral mostra em que projetos está em uso, com o projeto aberto primeiro e destacado (decisão 115).
- Componentes ganharam lugar próprio na barra lateral, por um botão no trilho: a lista mostra o retrato, o CLI, o modelo e o que cada um faz, com busca. Arraste um para o canvas e o terminal nasce onde você soltar; o "+" cria um componente sem abrir terminal nenhum, e o botão direito edita, duplica e exclui (decisão 116).
- Os templates de bancada também têm lista na barra lateral, com uma miniatura dos agentes e terminais no lugar deles; pelo botão direito você duplica e exclui (decisão 116).
- Template de bancada se monta e se edita num canvas próprio, onde nada roda: arraste componentes da barra lateral, ponha terminais com o comando que rodam ao abrir, puxe de um card a outro para ligar e salve. Abre pelo "+" da lista de templates ou por "Editar template…" no botão direito (decisão 117).
- O template guarda as ligações entre os terminais: a bancada criada dele já nasce com quem aciona quem, e a miniatura as mostra (decisão 117).
- Arraste um template da barra lateral para uma bancada aberta e os agentes e terminais dele entram onde você soltar, no mesmo arranjo e já ligados, somados ao que já estava lá; uma prévia mostra o conjunto durante o arrasto. Nome que já existe na bancada ganha número, como `qa-2`. Quem acabou de entrar fica realçado por alguns segundos, ou até você clicar no canvas (decisão 118).
- Cada skill tem um item em pixel art, entre 100 armas, ferramentas, livros e poções, numa cor à sua escolha; ele aparece na biblioteca, no card do terminal, no chat e no arrasto. Skill sem item escolhido ganha um automático, sem repetir na bancada (decisão 120).
- Janela "Skills da bancada": cada agente com as skills dele e, ao lado, as que valem para todos. Arraste uma skill de um agente para outro ou para todos, adicione várias da biblioteca de uma vez e tire com um clique; as globais levam um globo. As que o Claude já tinha instaladas ficam recolhidas, com um interruptor para desligar todas na bancada (decisão 120).
- Nos arquivos, os agentes ficam numa linha na lateral, embaixo do "Ir para arquivo": o anel mostra quem trabalha e quem espera você. Clique na linha para abri-la em grade, com o nome e o que cada um faz agora, e num agente para abrir um mini chat com ele por cima do editor (decisão 123).
- O pedido de permissão aparece também nos arquivos, ao lado das cabecinhas, e você responde dali (decisão 123).
- O terminal embaixo do editor ganhou o "+", que abre um terminal novo na pasta da bancada, e o botão de aumentar (decisão 123).
- Nos arquivos, o ícone de branch mostra os commits: o que não foi commitado, a branch inteira contra a principal e cada commit. Clique num deles para ver o diff como no GitHub, unificado ou lado a lado, e marque os arquivos já vistos (decisão 124).
- Nos arquivos, o botão Turnos mostra a progressão da bancada: o que cada prompt mudou na pasta, por agente, com o diff só daquele turno ou de tudo até ele. Vale para os turnos a partir desta versão, em pastas com git (decisão 124).
- No histórico do arquivo, cada commit tem "Ver o que mudou" (decisão 124).
- Peça uma mudança no próprio trecho, no editor e no diff: a caixa de comentário da prévia abre ali, você escolhe o agente (Tab troca) e manda na hora ou junta numa revisão; as linhas ficam marcadas e dizem se o agente está resolvendo, precisa de você ou terminou (decisão 125).
- A prévia web importa os logins de um perfil do Chrome, por um botão na barra dela, e os mantém em dia a cada 5 minutos, sempre do Chrome para a prévia. Dá para parar de sincronizar e limpar o que veio. Só no macOS (decisão 121).
- O topo do chat mostra os agentes da bancada pelo retrato, com um selo do estado (trabalhando, precisa de você, terminou): um clique fala com ele; outro abre a ficha, com ver só a conversa com ele, abrir o terminal, ir ao card no canvas e editar o papel. Os que não cabem ficam no "+N" (decisão 126).
- O terminal do chat e dos arquivos fica numa faixa no rodapé, como no VS Code, com os terminais da bancada à vista: clicar num deles, em "Terminal" ou usar ⌃` sobe o painel dali, com maximizar e um "+" que cria um terminal ou abre o de um agente. O botão da faixa de cima saiu. Maximizado, o pedido de permissão continua à vista (decisão 126).
- O retrato do agente se mexe conforme o estado: conta uma historinha enquanto trabalha, bate na tela quando precisa de você, comemora quando termina. Cada um tem a sua. Vale no card do canvas, no topo e no campo de mensagem do chat e nas cabecinhas dos arquivos. Quem terminou ou falhou segue respirando em vez de congelar, e nos outros lugares (mensagens, componentes, formulários) ele respira, pisca e olha para os lados, cada um no seu tempo. Com "Reduzir movimento" ligado no sistema todos ficam parados (decisão 127).

### Alterado

- Acesso remoto: no celular, as mensagens que você manda aparecem em azul, no chat das bancadas e no do Duo.
- No chat das bancadas, toda mensagem vai na hora: o agente a lê entre um passo e outro, sem parar o que faz, e várias seguidas chegam todas, em ordem. A que não pode entrar agora, por causa de uma pergunta aberta, por exemplo, diz por que espera e sai sozinha. Vale no computador e no celular (decisão 168).
- No chat do Duo, escreva em quantas mensagens quiser: a nova substitui a resposta que ele ainda está pensando, e ele responde a tudo de uma vez (decisão 168).
- O app do celular tem a logo do Egeon, a mesma do computador (decisão 166).
- Na prévia de um documento, o ✓ que ficava parado ao lado do trecho comentado agora mostra o andamento: gira enquanto o agente trabalha, avisa se ele precisa de você ou parou no meio e, quando termina, aparece por um instante e some. O que o agente mudou fica destacado por mais tempo e vai sumindo aos poucos. Vale no computador e no celular (decisão 164).
- Menu lateral novo: Procurar, Skills, Componentes e Templates em cima; "Suas bancadas", com as últimas em que você mexeu, e "Workspaces", com todos os projetos e a foto de cada um, no meio; contas e configurações no pé. Aberto, ele ocupa o lugar do trilho; recolhido, mostra também as fotos dos workspaces. O estado da bancada é um sinal à direita do nome, o preço saiu da lista e a busca passa a ser o "Ir para…" (decisão 148).
- Os ícones do app inteiro foram redesenhados numa família só: mesmo traço, mesmos cantos arredondados e quatro tamanhos. Para usar os seus, ponha um `icons.json` na pasta de dados do Egeon, com só o que quiser trocar, e reabra o app (decisão 139).
- As Configurações só fecham no X: clicar fora ou apertar Esc não as fecha mais.
- No canvas, a ligação entre dois agentes se mexe enquanto um falou e espera a resposta do outro, no sentido da conversa; sem conversa, fica parada (decisão 144).
- O chip de consumo no topo mostra só o custo da bancada; quanto tempo ela trabalhou e esperou você continua no painel que ele abre (decisão 135).
- O nome automático da bancada sai escrito normalmente ("Login com Google"), sem hífens, e aparece sendo escrito na barra lateral e no topo; no endereço, a forma com hífen também é aceita (decisão 133).
- A bancada revê o próprio nome a cada 5 turnos e o troca quando o trabalho muda de assunto. Os agentes seguem se achando pelo nome antigo, e renomear à mão trava o nome (decisão 133).
- Para quem usa o socket do Egeon em scripts: as rotas que mudam algo agora são `POST` (o `GET` de antes segue valendo), o método errado diz qual usar, e a lista completa do que dá para pedir, com entradas e saídas, está em `docs/catalogo-socket.html` (decisão 130).
- Para quem usa o socket: no canal ao vivo, o que o catálogo marca como interno só a janela do app usa; scripts e agentes recebem erro. As respostas HTTP agora trazem os nomes em `snake_case` (`max_sends`), com o antigo (`maxSends`) junto por um tempo, e o plano do maestro aceita os dois (decisão 131).
- A bancada em que um agente terminou mostra um check verde parado, no trilho e na barra aberta, no lugar do ponto verde que pulsava. O pulso fica só para quem precisa de você, e o app deixa de gastar CPU enquanto você não abre a bancada (decisão 127).
- O que você digita no terminal do Claude Code com ele trabalhando passa a aparecer no chat, como mensagem sua no meio da resposta (decisão 122).
- Os interruptores do app inteiro ficam azuis quando ligados e cinza quando desligados, com a bolinha sempre clara (decisão 120).
- O painel de skills virou só a biblioteca, separada em suas, já instaladas no Claude e do projeto; o que vale na bancada saiu da aba dele para a janela "Skills da bancada" (decisão 120).
- O card do terminal mostra os itens das primeiras skills e quantas valem ali, no lugar do ícone único (decisão 120).
- Bancada parada há 30 minutos fora da tela tem os agentes Claude Code e Antigravity fechados para devolver memória; cada um volta na mesma conversa quando você abre a bancada ou chega mensagem para ele, e o que for mandado enquanto isso espera ele subir. Terminais que não são agente continuam de pé (decisão 108).
- Na barra lateral, a bancada aberta sem nada a fazer diz "Pronta", com a luz acesa; "Parada", apagada, fica só para a bancada fechada. Nenhuma bancada de "Atuais" fica esmaecida (decisão 107).
- A aba Recentes se ordena pela conversa, como no WhatsApp: a bancada sobe quando você manda mensagem (pelo chat ou no terminal de um agente) e quando um agente termina ou pergunta algo para você. Ficar trabalhando ou esperando não mexe mais na ordem (decisão 106).
- O app passa a se chamar EgeonDeck, sem o "Next": `/Applications/EgeonDeck.app` no macOS; os dados continuam em `~/.egeon-next` (decisão 41).
- Os cards do canvas têm borda mais clara e um contorno escuro por fora: cards encostados deixam de se fundir e dá para ver onde cada um termina (decisão 44).
- O card do terminal tem cabeçalho novo: cada agente ganha um retrato em pixel art com o anel e o fundo na cor dele, a descrição ao lado do nome e uma etiqueta que diz o estado por extenso ("Trabalhando", "Precisa de você", "Terminou"…). O maestro leva uma coroa no retrato, no lugar da faixa dourada (decisão 111).
- Os botões do cabeçalho do terminal viraram um só, o ⋯, com copiar o endereço, abrir no Finder ou no VS Code, branch e worktree, editar e fechar. O caminho da pasta saiu do cabeçalho e o ⌘-clique nele deu lugar ao "Abrir no Finder" (decisão 111).
- A barra do agente ficou mais limpa e mostra o logo do CLI ao lado do modelo; num card estreito, esconde o ultracode e depois o esforço (decisão 111).
- A pastilha de skills do card do agente fica na barra dele, ao lado do ultracode, e diz "3 skills" em vez de só o número; o clique abre as skills do terminal, como antes (decisão 111).
- A borda do card só acende quando importa: azul-gelo no terminal em que você digita, laranja em quem precisa de você e vermelha em quem falhou (decisão 111).
- "Nova bancada" virou uma janela de dois passos, o projeto e a worktree, e cria numa worktree nova por padrão. Se um repositório de um multi-projeto recusa, nada fica pela metade: as worktrees dos outros são desfeitas e dá para tentar de novo (decisão 112).
- A worktree de uma bancada nova sai limpa da branch escolhida: as alterações sem commit, que antes iam junto, ficam na pasta do projeto. Duplicar uma bancada continua levando (decisão 112).
- Criar e editar workspace ganhou uma janela nova: a imagem se troca clicando nela, cada pasta mostra a branch em que está e quantas bancadas tem, e o multi-projeto se edita na própria linha, sem abrir outra janela. Para criar um workspace é preciso ter nome e ao menos uma pasta (decisão 113).
- No menu do app, "Novo terminal" virou "Novo agente" e "Novo terminal comum" (decisão 114).
- O terminal comum tem formulário próprio, ao criar e ao editar: comando, nome e pasta. Sem nome, ele sai do comando ("npm run dev" vira "dev"), e o endereço aparece enquanto você digita (decisão 114).
- Criar e editar um agente ganhou uma janela nova: o avatar grande, os CLIs com logo, a conta, as pastas e as regras em lista (Enter acrescenta, clicar edita, × tira). "De um componente" tem busca e mostra o papel, o modelo e as regras de cada um (decisão 115).
- Salvar um agente como componente cria sempre um componente novo: se o nome já existe, ele sai com "-2" e a janela avisa, em vez de trocar o que estava salvo (decisão 115).
- "Salvar como template" abre o canvas do template já preenchido com a bancada, para você ajustar e dar o nome antes de salvar (decisão 117).
- A lateral dos arquivos mostra só o projeto; o ícone de branch conta e lista tudo o que não foi commitado, inclusive o que um agente mudou por comando, e a pasta nova se abre ali para mostrar os arquivos dela. O histórico do arquivo foi para o canto das abas, e a busca no projeto fica no ⌘⇧F (decisão 123).
- Selecionar um trecho no editor mostra "Pedir mudança" no lugar de "Citar no composer" e "Mandar para" (decisão 125).
- O painel do terminal nos arquivos mostra só terminais comuns, sem os agentes (decisão 123).
- Com um agente editando o arquivo aberto, o aviso aparece só quando você tenta digitar (decisão 123).
- As mensagens do chat têm o retrato do agente, a função ao lado do nome e o estado e a hora no pé do balão; o custo fica na dica da hora (decisão 126).
- O campo do chat ficou mais simples: mostra para quem vai e junta anexo, comandos e menção num "+" (decisão 126).
- A ficha do agente no chat mostra também o modelo, o esforço e quanto do contexto ele já usou; no campo de mensagem ficam o modelo, o esforço e a barra de contexto, que abre os tokens e o "Limpar contexto…" (decisão 126).
- O botão de enviar do chat virou uma pílula com o aviãozinho, e ⌘U anexa um arquivo (decisão 126).
- No chat os balões ficam do tamanho do texto, a conversa entre agentes vira uma pílula com os rostos de quem participou, e o pedido de permissão aparece no topo do campo de mensagem, com o comando na linha de baixo (decisão 126).

### Corrigido

- A mensagem mandada no chat logo ao abrir o app não se perde mais. Se não há agente aberto para receber, o app avisa e devolve o texto ao campo (decisão 168).
- O agente que você interrompe com Esc deixa de aparecer como trabalhando (decisão 169).
- A voz, no chat e no Duo, aparece também no app instalado, e reinstalar não a tira mais. Antes só o app de dev a mostrava (decisão 136).
- Acesso remoto: quando o relay pede uma chave de acesso, ou não aceita a que você pôs, o Egeon diz isso e para de tentar, em vez de ficar em "Reconectando…" para sempre (decisão 138).
- Acesso remoto: com um relay que só existe dentro do computador, a tela de parear e o celular dizem isso, em vez de culpar a internet do celular (decisão 138).
- O modelo, o esforço e o contexto não somem mais do chat quando ele divide a tela com o canvas ou os arquivos: no espaço estreito ganham uma linha própria. A conversa que abre ao lado dos arquivos tem os mesmos controles, o microfone e o botão de voz.
- O esforço do agente aparece antes da primeira resposta dele, também com o modelo padrão da conta. Ficava "—".
- No topo do chat e ao lado dos arquivos, o rosto do agente com o terminal fechado não fica mais apagado.
- Com o teclado numa página da prévia, os atalhos do app que não estão no menu (⌘J, ⌥⌘\, ⌃`) voltam a funcionar, uma vez por aperto.
- A conta do Claude com assinatura não aparece mais com limite desconhecido: enquanto o número não chega, o menu diz que ele vem na próxima resposta do agente.
- No chat, o texto selecionado continua selecionado quando o mouse passa por outros balões ou sai deles, também depois de rolar e na seleção por clique duplo.
- Na prévia de sites, ⌘C, ⌘V, ⌘X, ⌘A e ⌘Z agem na página em que você clicou, e não no campo do chat. De volta ao chat ou ao terminal, agem neles.
- Na prévia de sites, a seleção e o campo em que você digitava continuam lá quando você troca de app e volta.
- Link dentro de negrito (`**[nome](endereço)**`) abre no clique, no chat e no leitor de documentos. No chat aparecia o texto cru, com colchetes e endereço; negrito ou crase no nome do link, e código dentro de negrito, também deixam de mostrar os sinais (decisão 90).
- O custo volta a contar o Fable 5.2, o Opus 5.6 e o Sonnet 5.6 em quem instalou o Egeon há pouco: o Claude Code deixou de trazer a tabela de preços, e a do Egeon estava desatualizada. A leitura de cache do Sonnet 5.5 também estava com o dobro do preço.
- Arrastar o mouse no campo de mensagem do chat seleciona o texto e mostra a seleção; antes nada acontecia. Vale também para o texto dos itens da fila.
- Os modelos novos do Claude Code (como o Opus 5.6 e o Sonnet 5.6) voltam a aparecer na escolha do agente: desde a versão 2.1.338 do CLI o Egeon parava no catálogo antigo (decisão 119).
- A conversa entre agentes deixou de encher o chat: a resposta de um agente a um pedido que o maestro mandou junto com outros, num comando só, entra no bloco recolhido da troca em vez de aparecer solta na linha do tempo (ADR-083).
- Bancada com histórico grande de conversa entre agentes não trava mais o app: com agentes trabalhando, o chat remontava a conversa inteira várias vezes por segundo e o canvas e a troca de chat engasgavam. Agora a leitura que não traz nada novo não remonta, a conversa entre agentes é cruzada por um índice, o histórico é lido só do ponto em que parou, e a janela que cresce sozinha com as mensagens novas tem teto.
- O Claude Code 2.1.35x não pergunta mais "Adding a new directory: …/skills/mounts/…" ao abrir um terminal: o app aceita de antemão a pasta das skills do nó e, se o diálogo aparecer, escolhe "Yes, add it". Antes, o "não" padrão subia o agente sem as skills do Egeon (decisão 93).
- Abrir uma bancada com vários agentes Claude não quebra mais o `.claude.json` ("Configuration error … isn't valid JSON"): as gravações de confiança dos nós que sobem juntos entram em fila, cada uma no seu arquivo temporário (ADR-071).
- A barra de contexto do agente se enche até a porcentagem lida: aparecia sempre vazia (decisão 111).
- A borda do card aparece em volta dele todo: o fundo do terminal a cobria, e o azul do foco, o laranja e o vermelho só se viam no cabeçalho (decisão 111).
- Editar um agente criado de um componente e numerado ("revisor-2") não muda mais o endereço dele ao salvar (decisão 115).

### Removido

- O limite de envios das ligações: agentes ligados conversam quanto precisarem, sem "cadeia recusada". Saíram o número no meio da linha e a janela que o editava; bancadas, templates e planos que o traziam continuam abrindo (decisão 145).
- A fila de prompts saiu da barra do canvas, dos menus e do chat, até ganhar um desenho melhor; ⌘↵ no chat agora envia. Um card de fila que você já tenha continua funcionando (decisão 141).
- "Nova bancada de template…" e "Nova bancada a partir de worktree…" no menu +: as duas escolhas agora estão na janela da bancada nova. Também saiu dela a opção "Outra pasta…" (decisão 112).
- Abrir uma segunda bancada na worktree de uma bancada aberta, escrevendo a branch dela: a janela diz que a branch está em uso e oferece outro nome (decisão 112).
- Transformar um terminal comum em agente, ou o contrário, ao editar: cada um tem agora o seu formulário (decisão 114).
- A seção "Mudanças da bancada" da lateral dos arquivos, que deixava de fora o que os agentes mudavam por comando (decisão 123).
- O chat não manda mais comando para terminal comum: ele é só para os agentes, e os terminais ficam no painel de baixo (decisão 126).

## [2.0.0-alpha.7] - 2026-12-20

### Adicionado

- Na janela dividida, a divisória entre duas bancadas redimensiona as duas (duplo clique volta às larguras iguais); arrastar a barra de uma divisão até outra troca as duas, como os grupos do VS Code (decisão 102).
- Janela dividida em bancadas: o botão de dividir no cabeçalho (⌥⌘\) abre outra bancada ao lado, até três na largura (cada divisão precisa de 440; no limite o botão apaga e diz por quê). Cada divisão tem a sua barra com o nome, os painéis, o custo e ×, borda na cor da bancada (acesa na que está em foco); clicar numa divisão a põe em foco, e o ⌘K ou o clique no trilho troca a bancada dela. Arrastar uma bancada do trilho para uma divisão a abre ali; as bancadas na tela sobem ao topo do trilho. ⌘J vai à próxima bancada que espera você. A divisão volta igual ao reabrir o app (decisão 102).
- `egeon preview <arquivo|url>` — o agente abre o documento ou o servidor de dev na prévia ao lado (decisão 100): o painel da direita abre se estiver fechado, no canvas ou no chat; no modo Arquivos, a bancada volta ao canvas ou ao chat de antes com a prévia à direita; em outra bancada, nada troca, e o painel já está aberto quando você entrar nela. A prévia de markdown que ele abriu segue a escrita: a cada versão nova, rola até o primeiro trecho que mudou, e o que ele escreveu entra com um fade suave e fica destacado por um instante; se você rolar, ela para de seguir até você voltar ao fim ou ao trecho da última mudança. O card dele mostra "<arquivo> aberto à direita", e o clique leva à aba.
- No nó do Antigravity CLI, o cabeçalho do chat ganha o seletor de modo (padrão, aceitar edições, planejar), ao lado do esforço: trocar vale na mesma conversa, e o nó volta no modo escolhido. O maestro também escolhe o modo de cada nó Antigravity, só entre padrão, aceitar edições e planejar (pergunta 93 da proposta da migração).
- Skills do Egeon: uma biblioteca de skills sua, aberta pelo botão Skills da bancada, com editor para criar e editar. Cada skill vale em todas as bancadas (global) ou só onde você a põe: arraste para o canvas (a bancada inteira) ou para um card (só aquele terminal), e desligue uma skill num terminal ou uma global na bancada. No Claude Code a mudança chega no próximo turno, sem reiniciar o terminal; o chip no card mostra o que ele recebe e de onde. No chat, o botão Skills da conversa e o painel do Geral (quem tem o quê) mostram as mesmas skills, o / do composer lista as do agente e as da biblioteca, a conversa marca quando o agente usou uma skill e quando você muda alguma (decisão 93).
- A resposta que você dá a uma pergunta do agente fica no chat: a bolha dele lista as perguntas, e a sua resposta entra como balão seu, com cada pergunta e o que você escolheu, ou que recusou (decisão 91).
- Editor de arquivos da bancada: ⌘⇧E (ou o botão "Arquivos ao lado" na barra do canvas e no cabeçalho do chat) abre o projeto ao lado do canvas ou da conversa, com a árvore, as mudanças de cada agente nesta conversa (+N −N, na cor dele), abas, divisão (⌘\), realce de sintaxe e a margem de cada linha na cor do agente que a escreveu; o terceiro modo, Arquivos (⌥⌘3), põe o editor na tela inteira com o histórico do arquivo (cada edição dos agentes e os commits). ⌘P busca arquivos, `#` símbolos e `>` comandos; ⌘⇧F busca no conteúdo. ⌘S grava; edição não salva sobrevive à troca de modo, o que mudou no disco recarrega sozinho ou, com edição sua, pergunta; enquanto um agente edita o arquivo, ele fica só de leitura. Fechar uma aba com edição não salva pergunta se salva, descarta ou cancela; o mesmo arquivo aberto nos dois grupos mostra o mesmo texto. Selecionar linhas oferece "Citar no composer" e "Mandar para" o agente, e o trecho vai com a mensagem; no chat, cada passo que editou ou leu um arquivo ganha o chip que o abre ao lado, e o card do agente avisa quando o arquivo aberto foi mexido por ele (decisão 94).
- Terminal embaixo do chat e dos Arquivos em tela inteira, como no VS Code: ⌃` (Ctrl+` no Windows e no Linux) ou o botão de terminal da barra de cima abre e fecha o terminal vivo de um nó da bancada, com teclado. No chat ele mostra o agente da conversa aberta; nos Arquivos, o último nó em que você clicou no canvas; as abas do painel trocam entre os terminais da bancada, e a altura se arrasta pelo divisor e fica para a próxima vez enquanto o app está aberto (decisão 94).
- Prévia de markdown no editor de arquivos: clicar num `.md` na árvore, no ⌘P, num chip do chat ou nas mudanças abre o documento renderizado numa aba com olho (⌥-clique abre o texto), e ⌘⇧V (Ctrl+Shift+V fora do macOS), "Abrir prévia" na trilha ou `> Abrir prévia` no ⌘P alterna entre os dois na mesma aba. A leitura ocupa a largura do painel, com o índice "Neste documento" à direita quando cabe, os alertas `> [!NOTE]`, `[!TIP]`, `[!WARNING]` em cor própria e a pergunta aberta `> [!QUESTION]` com "Responder"; ela se refaz quando o arquivo muda no disco, sem perder a rolagem. Selecionar um trecho (ou clicar no marcador do bloco) abre "Comentário em <seção> para <agente>": ⌘↵ envia na hora, ↵ junta à revisão, e a barra de baixo manda todos de uma vez, cada comentário junto do trecho dele, para o último agente que editou o arquivo (ou o do composer, ou o primeiro agente da bancada, ou o que você escolher no cabeçalho). O trecho juntado fica tingido na cor desse agente, com sublinhado, até a revisão ser enviada ou descartada; clicar nele reabre o comentário para editar. No chat, a sua mensagem mostra o chip de cada trecho citado ("spec-checkout.md › Regras de frete") com o comentário embaixo, no lugar do código, e a conversa do agente mostra os comentários que ainda esperam (decisão 98).
- Prévia web no editor de arquivos (macOS; no Windows e no Linux a aba avisa e oferece abrir no navegador): ⌥-clique num link `localhost` ou `127.0.0.1` no chat, ⌥⌘-clique no terminal, `> Abrir prévia web` no ⌘P ou o endereço digitado na barra abre o servidor de dev numa aba ao lado, com voltar, recarregar (⌘R) e a largura de computador, tablet (768) ou celular (390). A página recarrega sozinha quando um agente da bancada salva um arquivo ("recarrega quando front salva"), e o pé mostra quando e por qual arquivo, junto com os avisos e erros do console, listados no clique. "Escolher elemento" realça o que está sob o mouse e, no clique, mostra `div.classe · Arquivo.tsx:12` (quando a página diz de onde ele veio) com Citar no composer, Mandar para o agente e Abrir o arquivo; o card do agente ou terminal que abriu o link mostra "localhost:5173 aberto à direita". Um `.html` da bancada abre na mesma prévia, servido pelo core em `127.0.0.1` e recarregado a cada mudança na pasta da bancada (decisão 99). Qualquer endereço da web colado na barra abre ali (`claude.ai/…` e `figma.com/…` sem o `https://`), já logado: a prévia usa o perfil "pessoal" dos nós web, e o "Entrar com Google" e outras janelas de login abrem numa janela própria que fecha sozinha ao terminar (decisão 98).
- O ícone do Egeon no Dock do macOS, e no dock do Linux que mostra contador (Ubuntu, Dash to Dock, KDE Plasma, Plank), mostra quantos terminais esperam você ou terminaram sem você ver, como o do Slack (decisão 92).

### Alterado

- A barra lateral abre na aba Recentes, em vez de Todas.
- "Quem tem o quê", no painel de skills, vira uma linha por skill com os agentes em que ela vale em etiquetas (na cor de cada um, e quantos de quantos); o clique abre um popover com uma caixa por agente, no lugar da grade com uma coluna por agente, que não cabia com muitos.
- O painel de skills abre em "Nesta bancada", que fica só com "Skills ativas na bancada" (e as globais): saem as seções "Da bancada" e "Por terminal", e o popover de cada skill ganha "Ver a skill" e "Tirar da bancada" (ou "Desligar na bancada", para as globais e as de fora).
- A seção "Globais" de "Nesta bancada" fica sempre à vista e mostra também as skills importadas e as do repositório, que valem para todos os agentes, cada uma com o seu interruptor de desligar na bancada; a importada e a do repositório desligadas ali saem de todos os agentes quando cada terminal reiniciar (decisão 93).
- As listas de skills (biblioteca, ativas na bancada e globais) ganham um fio entre uma skill e a seguinte.
- Os títulos de seção do painel de skills ficam maiores e com mais respiro do conteúdo.
- Na janela dividida, o fio e o brilho da bancada ficam só em volta do conteúdo da divisão, abaixo da barra dela (decisão 102).
- Trocar o foco entre as divisões da janela dividida não pisca mais a tela: a divisão deixou de recriar o conteúdo a cada clique.
- Na prévia do markdown, o trecho comentado fica marcado no azul da seleção, mais forte, e uma faixa azul vai do primeiro ao último bloco de cada comentário, ao lado do selo em vez de por cima dele; o selo fica no topo, onde a marcação começa (decisão 101).
- O painel de skills tem o cabeçalho da barra de bancadas: as abas com o sublinhado que desliza e, à direita, buscar (nas duas abas), + (nova skill, no lugar do botão grande) e recolher, com o mesmo ícone de recolher nas duas barras.
- O trilho de bancadas fica sempre à esquerda: abrir a barra lateral põe a coluna ao lado dele em vez de escondê-lo. Ao lado do trilho cabe um painel por vez: abrir a barra lateral fecha o de skills, e abrir o de skills recolhe a barra.
- As skills da bancada saíram da barra do canvas e do topo da Geral no chat e ficam à esquerda: o botão Skills no trilho abre o painel numa coluna fixa ao lado das bancadas, que as empurra, igual no canvas, no chat e no editor. A aba "Nesta bancada" ganhou o adicionar da biblioteca e a grade "Quem tem o quê" que era do chat (decisão 93).
- O clique no ícone de um painel (Canvas, Chat, Arquivos) troca para ele em vez de abri-lo ao lado; pôr um painel ao lado é arrastando o ícone para a bancada (decisão 102).
- A barra lateral tem um modo só, o do chat: aberta, é a coluna fixa ao lado das bancadas, no fundo como era no chat, que as empurra em vez de flutuar com vidro por cima; recolhida, fica só o trilho. Passar o mouse no trilho não a abre mais (decisão 102).
- Canvas, Chat e Arquivos deixaram de ser modos e viraram painéis lado a lado: os três ícones do cabeçalho (⌥⌘1, ⌥⌘2, ⌥⌘3) ligam e desligam cada um, em qualquer combinação, sempre com um aberto; ⌥-clique deixa só aquele. A divisória entre dois painéis aparece ao passar o mouse: arrastar muda as larguras. Com mais de um painel aberto, levar o mouse ao cabeçalho da janela (na janela dividida, à barra da divisão) desce o cabeçalho de cada painel por cima do conteúdo, sem disputar o alto do painel com as abas do editor e da prévia: arrastá-lo e soltar sobre outro painel troca os dois de lugar, e o × o fecha; arrastar um ícone do cabeçalho até uma borda marcada abre o painel ali (Esc cancela). A ordem e as larguras ficam salvas por bancada. O trilho de bancadas fica sempre à esquerda, e o cabeçalho perdeu voltar e avançar. Numa divisão estreita, o painel que não cabe espera a divisão crescer (decisão 102).
- A prévia que o agente abre com `egeon preview` é uma janela à parte, numa coluna própria à direita da bancada, fora dos painéis: trocar para o chat, o canvas ou os arquivos não a fecha, e ela não abre o painel Arquivos. Mostra só as abas dela e a prévia, sem o trilho, a árvore, os grupos nem a barra de status do editor: é o mesmo componente de prévia que o editor usa numa aba, sem nada do editor junto. O markdown nela tem tudo da prévia do editor: índice, seguir a escrita, selecionar para comentar, comentários numerados, a barra de revisão com Enviar e Descartar, o clique que reabre e a lixeira. Como no Claude Desktop, ela é do agente: você lê ou fecha, sem botão que a leve ao editor (nem na trilha do arquivo); o botão de arquivos só abre e fecha o painel Arquivos; fechar a última aba fecha a janela; o card do agente leva à aba dele na janela. A prévia que você abre no editor continua aba do editor (decisão 101).
- O `.html` da bancada abre na prévia por HTTP, como num navegador com servidor (o Live Server do VS Code): o core serve a pasta da bancada em `127.0.0.1`, então `fetch`, módulos JS e caminhos absolutos funcionam, e a página recarrega sozinha a cada arquivo salvo, por qualquer autor. A barra continua mostrando o caminho do arquivo; "Abrir no navegador" (e, no Windows e no Linux, a própria aba) abre o mesmo endereço (decisão 99).
- A roda do mouse rola deslizando no app todo (listas, chat, editor, prévia, terminal e canvas): cada degrau anda em 120 ms, desacelerando, e degraus seguidos somam; o trackpad e o ⌘+roda do zoom continuam como estavam.
- Arquivos e pastas ganham o ícone do tipo, no estilo da extensão Material Icon Theme do VS Code: na árvore (pasta aberta e fechada), nas abas, no ⌘P, na busca, nas mudanças por agente, nos chips de arquivo do chat e nos anexos e citações do composer. O ícone segue o nome exato do arquivo (Dockerfile, .gitignore, package.json), depois a extensão (.d.ts e .test.ts antes de .ts) e o nome da pasta (decisão 97).
- As cores do editor de arquivos vêm do tree-sitter, como num editor de código de verdade: parâmetro, propriedade, tipo, macro, namespace, escape e rótulo ganham cor própria, no espírito do Dark Modern do VS Code dentro do Graphite. Enquanto você digita, as cores andam com o texto, sem piscar: a palavra que você digita segue na cor dela, Enter leva cada lado com a sua, e só o que é novo de verdade (linhas coladas) se colore numa pausa curta; linguagem sem gramática continua com o realce de antes (decisão 96).
- O editor de arquivos fica mais leve em arquivo grande: digitar não reconstrói mais o editor inteiro a cada tecla, as cores se refazem só nas linhas que mudaram (sem mandar o arquivo todo ao core a cada pausa), e com o editor fora da tela a bancada não acompanha o git dos arquivos (decisões 94 e 96).
- O nó do Antigravity CLI aprende a rodar o `egeon` sem pipe nem python, o que passa sem pedir a você; a conversa retomada recebe o lembrete junto da primeira mensagem, sem turno a mais (pergunta 94 da proposta da migração).
- O maestro monta bancada mista: escolhe CLI, modelo e esforço de cada agente pelo papel, só entre os CLIs instalados, e pergunta quando dois servem igual. O `egeon models` diz quais CLIs estão instalados, o `egeon plan` recusa CLI ausente e avisa de agente sem CLI, modelo ou esforço escolhido. Cada CLI entra só com os modelos do próprio fornecedor (Claude no Claude Code, Gemini no Antigravity, GPT no Codex; o OpenCode, que roda qualquer modelo, fica livre e passa a aceitar modelo no formato `provider/model`); no cabeçalho do nó, a lista do Antigravity continua completa (pergunta 92 da proposta da migração).
- O Antigravity CLI como maestro não pede mais permissão para os próprios comandos `egeon` (aprovar e negar pedidos do time, `plan`, `bench`, `models`, `permissions`; o `apply` ainda pede), nem quando vêm ligados por `&&`, `;`, `||`, parênteses ou com um `echo "=== título ==="` no meio; pipe para outro programa continua indo para a bandeja. Qualquer nó do Antigravity também marca, pergunta e comenta a tarefa da fila (`egeon task`) sem pedir permissão. Num nó do Antigravity, o `egeon allow --always` vale como permitir, já que o `agy` não guarda "sempre" (pergunta 94 da proposta da migração).
- Nas perguntas do agente, cada pergunta vem no seu bloco ("Pergunta 1 de 2") e diz se é de uma escolha ou de várias: círculos (rádio) para uma, quadrados (caixa) para várias. Escolher não envia mais na hora: as respostas vão juntas, com "Responder" (decisão 91).
- Nas perguntas do agente, cada pergunta vem no seu card, sobre fundo neutro, e diz se é de uma escolha ou de várias; as opções ficam uma por linha, com círculo (rádio) para uma e quadrado (caixa) para várias. Escolher não envia mais na hora: as respostas vão juntas, com "Responder" (decisão 91).

### Corrigido
-- No Windows, os arquivos que o agente toca voltam a ser reconhecidos na bancada (marcas no editor, prévia seguindo a escrita, revisão): a pasta da bancada não casava com o caminho do agente.
 Na janela dividida, arrastar uma skill do painel acendia e aceitava a soltura nas duas bancadas; agora só a bancada do painel mostra onde soltar e recebe a skill (decisão 93).

- Com só o Chat aberto, a conversa ocupa a janela toda, em vez de ficar numa faixa no meio (decisão 102).
- A janela não se refaz inteira a cada mudança de um agente, nem a cada quadro ao arrastar a divisória dos painéis: menos travadas com agentes rodando (decisão 102).
- Os comentários da revisão na prévia de markdown têm cada um o seu número (1, 2, 3…, na ordem em que foram feitos), em vez de todos aparecerem como 1; o último bate com a contagem da barra. E cada comentário juntado se apaga sozinho, à vista: o contador da barra de revisão abre a lista dos comentários (número, trecho e texto), com uma lixeira por linha, e clicar na linha leva ao trecho e reabre a caixa, que tem a lixeira dela. O Descartar da barra continua levando todos (decisão 98).
- Clicar num trecho comentado da prévia de markdown reabre o comentário mesmo quando o mouse anda um pouco entre apertar e soltar, em qualquer dos blocos que ele cobre, e de novo no mesmo ponto depois do Esc; o selo do número também o reabre (com dois comentários no bloco, pergunta qual), em vez de começar um comentário novo (decisão 98).
- Um comentário da prévia de markdown que cobre vários blocos é um só, como no GitHub: um selo, no último bloco do trecho, uma faixa contínua ao lado do texto ligando os blocos, e o mouse em qualquer parte acende o trecho inteiro, em vez de um selo repetido por bloco (decisão 98).
- A prévia web e o nó web do canvas voltam a rolar com a roda do mouse e o trackpad, a receber o clique e a deixar arrastar a própria barra de rolagem, no macOS: a área de soltar arquivos do app e o brilho da cor da bancada ficavam por cima da página e tomavam esses eventos assim que o mouse passava sobre ela (decisão 98).
- A prévia de markdown rola sem travar em documento longo (centenas de títulos), e o índice "Neste documento" acompanha a leitura sem engasgar (decisão 98).
- Mensagem do chat que o core recusa não some mais: o texto e os trechos de arquivo citados voltam ao composer, e um aviso diz o porquê (decisão 94).
- O card de um agente do Antigravity CLI mostra a conversa dele inteira, como o terminal do Claude: as mensagens que recebeu de outro agente, o pensamento e os passos de cada turno, ao vivo e no histórico (pergunta 95 da proposta da migração).
- Numa bancada com o Antigravity CLI, a conversa entre agentes aparece como com o Claude: quando o maestro manda tarefas a vários agentes de uma vez, cada envio aparece na bolha dele e a troca abre com o pedido, o pensamento e os passos de cada um, ao vivo e no histórico, inclusive o que já estava gravado (decisão 83).
- Um agente com mensagens na fila não apita a cada uma que termina: avisa uma vez, quando a fila esvazia (decisão 92).
- O ↻ do card do agente reinicia o terminal, mantendo a conversa, em vez de limpar o contexto — que segue no painel do contexto (decisão 31).
- No chat, o endereço do servidor local sem `http://` (`localhost:3000`, `127.0.0.1:8080`) e a URL em negrito também viram link clicável (decisão 90).
- O trecho em `código` no chat mostra o realce quando é selecionado; antes o fundo dele cobria a seleção (decisão 90).

### Removido

- A coluna de conversas à esquerda do chat saiu: sem as conversas privadas, ela só repetia a Geral (vai ser reformulada).
- O botão "Arquivos ao lado" saiu da barra do canvas e do cabeçalho do chat: quem abre e fecha o Arquivos é o ícone dele no cabeçalho da janela (⌘⇧E continua) (decisão 102).

## [2.0.0-alpha.6] - 2026-12-09

### Adicionado

- Paleta "Ir para…" para buscar bancadas e conversas: ⌘K no macOS; no Linux e no Windows, Ctrl+K fora do terminal e Ctrl+Shift+K dentro dele (decisão 79).
- "Nova bancada de template…" no menu + da barra lateral (decisão 78).
- A pasta `workbenches/` ganha um índice (`INDEX.md` e `index.json`) que diz qual pasta é de qual bancada, com um resumo de cada uma (decisão 76).
- Os balões do chat mostram a prévia das imagens que você mandou; clicar abre a imagem grande (decisão 82).
- No chat, o botão de microfone usa a voz do próprio Claude: segure, fale e solte (decisão 81).
- No chat, a conversa entre agentes fica recolhida num bloco, como o pensamento: à vista só a entrega de cada um; aberto, todas as mensagens com "ver mais" (decisão 83).
- Botão "Abrir no VS Code" na barra do canvas, para a pasta da bancada, e no cabeçalho de cada terminal, para a pasta dele (decisão 89).
- No chat, a tabela que o agente escreve em markdown aparece como tabela, em vez das barras cruas (decisão 90).
- No chat, o agente citado no status ("consultando o papo…") e na capa da conversa entre agentes aparece na cor dele, como o nome no título.
- No chat, a conversa entre agentes mostra quem trabalha para quem: com ela fechada, uma linha ao vivo ("papo está trabalhando para claude · executando…"); aberta, cada mensagem traz o resumo do que o agente fez ("Pensou e enviou 1 mensagem"), e o clique abre todos os passos (decisão 83).

### Alterado

- Criar bancada pede só o projeto: o + abre a lista de projetos agrupada por workspace, sem nome nem template (decisão 78).
- A bancada se nomeia sozinha pelo primeiro prompt, resumido pelo CLI do terminal; renomear à mão continua valendo (decisão 77).
- ⌘K e o clique na trilha abrem a paleta "Ir para…" em vez da gaveta, e "Buscar bancada…" virou "Ir para…" (decisão 79).
- O maestro monta time, revisão e trabalho em paralelo com os terminais do Egeon, não com subagentes ou plugins do CLI.
- O modo chat ou canvas vale para o app inteiro: trocar numa bancada troca em todas, e abrir outra bancada mantém o modo em que você está (decisão 74).
- O terminal de agente novo já nasce maestro: o interruptor vem ligado no formulário, e o agente desenhado no canvas também (decisão 75).
- A lista de CLIs do formulário do nó e do `egeon models` começa pelo Claude Code, seguido de Antigravity, Codex e OpenCode; os CLIs que você criou vêm depois, em ordem alfabética.
- O Gemini CLI sai e entra o Antigravity CLI (`agy`) na lista de CLIs de agente: o `agents.json` que você já tinha ganha o Antigravity e perde o Gemini, e os nós salvos com Gemini passam a abrir como terminal comum (decisão 84).
- O Antigravity CLI abre como chat do Egeon, sem a TUI dele: conversa pelo protocolo ACP (`agy acp`), pede permissão na bandeja de sempre (e ao maestro que aprova pelo time), e as perguntas dele viram botões com as opções (decisão 85).
- No nó do Antigravity CLI, o cabeçalho do chat mostra os modelos e os níveis de esforço que o `agy` oferece e o medidor de contexto dele. Trocar o modelo ou o esforço vale na mesma conversa, sem reiniciar o agente, e a escolha fica gravada no nó (decisão 85).
- No nó do Antigravity CLI, o `/` do composer lista os comandos do próprio `agy`, e o `/compact` aparece no chat como "Conversa compactada". O consumo dele entra no painel de consumo da bancada (decisão 85).
- O Antigravity CLI recebe a skill dos vizinhos e o manual do maestro por um plugin `egeon`, que o app grava em `~/.gemini/config/plugins/egeon/` a cada arranque (decisão 87).
- O maestro escolhe modelo e esforço de um nó do Antigravity CLI como faz com o Claude Code: o `egeon models` lista os modelos e níveis que o `agy` informou na última conversa aberta (ou avisa que ainda não os conhece), e o `egeon apply` troca o modelo ou o esforço de um nó no ar na mesma conversa, sem reiniciar (decisão 85).
- O Antigravity CLI não pede mais permissão para `egeon peers`, `status`, `peek`, `send` e `trace`, o canal da bancada. Vários deles seguidos, um por linha, também passam. Qualquer outro comando, ou um desses com algo a mais na linha, continua indo para a bandeja (decisão 88).

### Corrigido

- Mensagem de outro agente não responde mais a pergunta que está esperando você: ela fica na fila até você responder (decisão 80).
- No chat, a conversa de várias rodadas entre agentes fica toda recolhida na bolha de quem acionou: a resposta do agente consultado e a rodada seguinte não viram mais bolhas soltas, e à vista fica só o que o agente fala com você (decisão 83).
- No chat, o envio a outro agente aparece como "Pediu ao papo" ou "Respondeu ao claude" nos passos, em vez do comando `egeon send` cru; aberto, mostra a mensagem numa bolha mínima ("claude para papo" e o texto corrido), sem o heredoc nem o recibo JSON. Um `egeon send` citado em texto ou no `egeon trace` não conta mais como envio (decisão 83).
- Pergunta ou pedido de permissão do agente não some mais do chat depois de 10 minutos: ela fica até você responder, e o que você digita no chat não cai mais no diálogo como resposta (decisão 91).
- No chat, some o passo "Pensou" vazio: o Claude Code novo não grava o texto do pensamento, e o passo aparecia sem nada para abrir. O "pensando…" ao vivo continua.
- No chat, a URL solta na resposta do agente (inclusive entre crases) vira link e abre no clique (decisão 90).
- A conversa entre agentes gravada no histórico com o embrulho `<pasted_content id=…>` volta a ser conversa recolhida, com quem mandou, em vez de aparecer como prompt seu (decisão 83).
- A mensagem com imagem não aparece mais duas vezes no chat, e a imagem vira uma pastilha "imagem" no balão em vez de "[Image #N]" no texto.
- A limpeza automática de órfãos poupa o daemon do `agy remote-control`, como já poupava o do Claude Code, e um `agy` aberto num terminal do Egeon não se liga mais à conversa do `agy` que abriu o app (ADR-083).
- No chat, mensagem longa enviada a um agente aparecia com as marcas `<pasted_content id=…>` cruas no balão, porque o Claude Code novo repete o id ao fechar o texto colado; agora o balão mostra só o texto.

## [2.0.0-alpha.5] - 2026-12-04

### Adicionado

- No chat, a setinha ⌄ no canto do balão abre o menu da mensagem com "Responder": ela vai citada no composer e chega ao agente junto com o que você escreveu, com o cartão da citação na thread (decisão 72).
- No chat, arraste imagens e arquivos para qualquer ponto da conversa: um aviso "Solte para anexar" cobre a conversa e, ao soltar, as prévias aparecem no composer (miniatura para imagem, nome para os demais, com ✕ para tirar); enviar manda o texto com os anexos, em Agora ou em Fila (decisão 67).

### Alterado

- No chat, o botão de enviar é redondo, azul, com o aviãozinho branco deitado, como no mensageiro.
- No chat, clicar numa mensagem não pula mais para a mensagem de origem; só o cartão da citação leva até ela (decisão 72).
- No chat, o clique em "Executou N comandos" abre os passos e o clique seguinte fecha, sem precisar abrir tudo antes (decisão 71).
- No chat, enquanto o agente trabalha, o "pensou e executou" fica só no indicador de digitando; o balão chega inteiro quando ele fala, sem linha de status dentro (decisão 70).
- No chat, quando o agente termina, a última fala dele fecha com "terminou", dentro do balão, e qualquer clique no chat ou tecla no composer o dá por visto, como no canvas; quando ele pergunta, "precisa de você" (decisão 70).
- No chat, a linha de digitando diz o que o agente faz agora: "pensando…", "executando…", "lendo…", "consultando o revisor…", em vez de só "trabalhando" (decisão 70).
- No modo chat, o card da bancada na aba Recentes mostra de onde ela vem, como no canvas: a inicial do workspace e o nome do projeto.
- No chat, a resposta do agente chega em mensagens: cada vez que ele volta a falar depois de trabalhar, a fala vem num balão novo, em vez de crescer um balão contínuo (decisão 70).
- No chat, o agente ocupado (trabalhando, preparando, em segundo plano) aparece numa linha compacta — avatar pequeno, sinal, "claude está trabalhando · o que faz agora" — em vez do balão grande.
- No modo chat, o consumo fica encostado à direita da faixa de cima, sem a caixa de vidro, só com as divisórias entre os valores; e as bancadas da coluna viram cards normais, sem a seta de recolher.
- A aba Ativas da barra lateral virou Recentes: mostra as bancadas usadas nos últimos 7 dias, mesmo fechadas, da mais recente para a mais antiga, em vez de só as de pé (decisão 69).
- O que você digita no terminal de um agente aparece na Geral do chat, e as conversas privadas por agente saíram da coluna por enquanto: o que estava nelas aparece na Geral (decisão 68).
- No chat, o agente ocupado aparece no fim da conversa, onde viria a resposta: trabalhando, um balão dele com o giro e o que faz agora; em segundo plano ou aguardando outro agente, a ampulheta com o estado. Vale para cada agente (decisão 66).

### Corrigido

- No Linux, a limpeza automática de órfãos não encerra mais a sessão do sistema: ela enviava o sinal ao `systemd --user`, que adota os processos soltos, e você era deslogado de hora em hora (ADR-083).
- No macOS, o app não fecha mais sozinho ao acordar o Mac depois de um tempo parado: ele parava no primeiro quadro desenhado com a tela ainda acordando; agora não desenha com a tela dormindo e espera 2 s depois de ela ligar (decisão 73).
- No chat, a mensagem enviada não aparece mais duas vezes (o eco e a confirmada) quando o transcript devolve o texto com outra quebra de linha ou com a citação (decisão 72).
- O balão do agente no chat não mostra mais linhas finas entre as partes da mensagem.
- O "você confia nesta pasta?" do Claude Code numa pasta nova não aparece mais: o Egeon via um pai aceito (como `Documents`) e não gravava a pasta, mas o Claude só olha a própria pasta; e, quando o diálogo aparece, a resposta vai codificada como as suas teclas, em vez de a seta virar Esc e fechar o Claude (ADR-071).
- O aviso "Alguma precisa de você" não aparece mais escrito por cima das abas da barra lateral: era o rótulo do ponto laranja, que só o leitor de tela deve ler.
- A fala do agente que vem depois de uma tarefa em segundo plano terminar não some mais da Geral: o aviso da tarefa era lido como um prompt digitado no terminal, e a resposta ia para o privado (decisão 60).
- Toda fala do terminal entra no chat: o turno interrompido com Esc e o prompt digitado enquanto o agente trabalhava, que não tinham fim próprio, eram perdidos; o resumo da compactação, a marca do Esc e os comandos `!` não aparecem mais como se fossem mensagens suas (decisão 60).

## [2.0.0-alpha.4] - 2026-12-03

### Alterado

- No Linux o app desenha com o Skia em vez do Impeller: em GPU integrada ocupa menos memória de vídeo e pesa menos ao arrastar o canvas; `EGEON_RENDERER=impeller` volta ao Impeller (decisão 59).
- No chat, comandos, leituras, edições e o pensamento do agente ficam recolhidos numa linha que resume o trecho ("Pensou e executou 3 comandos ›"), como no Claude desktop; o clique abre os passos e cada passo o seu detalhe (decisão 60).
- Agente que termina ou pergunta algo enquanto trabalha para outro agente não te notifica mais: o card e a barra lateral mostram o estado dele, e o aviso vem de quem você acionou (decisão 61).
- A coluna do chat virou a lista de conversas: a Geral, da bancada inteira, e uma conversa privada por agente, com avatar, a última fala e a hora; o que você fala no privado (ou digita no terminal do agente) não aparece na Geral (decisão 63).
- O chat fica no fundo mais escuro do app, com uma textura de rabiscos discreta atrás da conversa, e as filas saíram da coluna do chat (continuam no canvas) (decisão 63).
- No modo chat, a borda na cor da bancada contorna só a conversa, não a lista de conversas (decisão 63).
- No canvas, a faixa de cima fica separada do conteúdo: o canvas vai de borda a borda, e o trilho e a gaveta de bancadas flutuam dentro dele, alinhados com a barra de ações (decisão 64).
- O canvas não tem mais o composer flutuante: para falar com o time, use o chat ou o terminal do agente (decisão 64).
- No chat, a barra lateral é uma coluna de bancadas com as abas Todas e Ativas, a própria bancada é a conversa geral (clicar nela abre a Geral) e embaixo dela vêm as conversas privadas com cada agente; o trilho e a gaveta saem do modo chat (decisão 65).
- A fila de prompts da bancada volta ao chat: uma faixa acima do composer mostra quantos itens esperam e o próximo, e o botão Fila abre ao lado da conversa o que roda agora, os próximos e os feitos, com subir, tirar, enviar agora, mandar de novo e Pausar/Retomar (decisão 66).
- O composer do chat ganha o seletor Agora | Fila: em Fila o enviar põe o texto na fila (e cria uma, ligada ao agente, se a bancada não tem); editar um item da fila carrega o texto no composer, e ↵ salva (decisão 66).
- No composer do chat, o agente que recebe mostra as pastilhas de modelo, esforço e contexto, com os mesmos menus do card; a Geral pode mandar para "todos", e no privado o destino é fixo, sem @ (decisão 66).
- A conversa do chat tem cabeçalho: na Geral, quem está nela; no privado, o agente com endereço e estado, o papel e regras e abrir no canvas; o consumo da bancada sobe para a faixa de cima no modo chat (decisão 66).
- O chat tem cara de mensageiro: a resposta de cada agente é um balão com avatar, nome e o bico curvo, e a sua mensagem é o balão azul do Telegram (decisão 62).
- No chat, o trabalho de um agente para outro vira uma linha recolhida, com o spinner e o que ele faz agora enquanto trabalha; a mensagem entre agentes abre ao clicar (decisão 61).

### Corrigido

- A última fala do agente não some mais do chat: o turno era gravado antes de o Claude Code terminar de escrevê-la, e agora é relido até fechar (decisão 60).
- Rolar o chat para cima atrás de mensagens antigas não devolve mais a conversa ao fim sozinha (decisão 60).
- Mensagem longa de um agente para outro não aparece mais no chat como se fosse sua, com o texto cru do `<pasted_content>` (decisão 61).
- O cronômetro do chip de consumo conta segundo a segundo enquanto a bancada trabalha ou espera você, em vez de só mudar quando tudo para; os dígitos do tempo e do custo rolam ao mudar.
- As versões de teste (alpha, beta) voltam a se atualizar pelo app: procuravam só a versão estável mais recente, que para o GitHub ainda era a 1.8.0, e diziam estar em dia (decisão 58).
- O Claude Code não para mais na pergunta "você confia nesta pasta?": o Egeon responde sim sozinho, inclusive quando a pasta da bancada não existe e o agente sobe na raiz (ADR-071).

## [2.0.0-alpha.3] - 2026-12-01

### Corrigido

- O spinner e a borda que gira de quem está trabalhando voltam a andar lisos e na velocidade certa: a 10 quadros por segundo pareciam travados, e com o app ocupado ainda desaceleravam.

## [2.0.0-alpha.2] - 2026-12-01

Segunda versão de teste do app novo, agora para macOS, Linux e Windows.

### Adicionado

- App para Windows (x64, Windows 10 1809 ou mais novo): terminais no PowerShell, agentes, canvas, chat e a janela de Processos; sai num zip, sem instalador (decisão 54).

### Alterado

- A bancada que parou ganha uma bolinha pulsando na lateral da linha da barra aberta: laranja quando precisa de você, verde quando terminou; no trilho recolhido, o ponto no canto da pastilha (decisão 56).
- A gaveta de bancadas aberta pelo botão "Todas as bancadas" fica aberta até você fechar (no mesmo botão, no recolher do cabeçalho, com ⌘/ ou com Esc quando o foco está nela): clicar no canvas não a fecha mais. Aberta só passando o mouse, continua sumindo quando ele sai.
- A notificação do sistema sai também com o app na frente quando o agente é de outra bancada, fora da tela; na bancada à vista fica só a borda (decisão 56).
- Terminal fora da vista do canvas não é redesenhado (ao voltar, mostra o estado de agora de uma vez), e com o zoom abaixo de 50% cada terminal se redesenha no máximo 4 vezes por segundo: muitos agentes escrevendo com o canvas afastado pesam bem menos na GPU (decisão 57).
- No Windows e no Linux os atalhos do app passam a ser Ctrl+Shift (Ctrl+Shift+P abre Processos, Ctrl+Shift+W fecha a aba, Ctrl+Shift+1…9, Ctrl+Tab e Ctrl+PgUp/PgDn vão às abas…) no lugar do ⌘, que lá é a tecla Win/Super; no terminal, Ctrl+Shift+C copia, Ctrl+Shift+V cola e Ctrl+C continua interrompendo. Sem barra de menus, o menu ☰ no cabeçalho da barra lateral reúne os itens do menu do app; o macOS não muda (decisão 55).
- No Windows e no Linux o Ctrl faz o papel do ⌘ nos gestos: Ctrl-clique abre o link (no terminal e no subtítulo do card), Ctrl+roda dá zoom no canvas e Ctrl+V cola na fila (decisão 55).
- No Linux, terminais e agentes sobem no seu shell (bash, zsh ou fish), com a sua configuração (`~/.bashrc`, `~/.profile`): o PATH, o nvm e o `claude` instalado pelo npm valem dentro do Egeon, e o zsh deixa de ser exigido (decisão 53).

### Corrigido

- A interface gasta bem menos CPU e GPU: spinners e pulsos andam juntos num relógio de 10 quadros por segundo, em vez de pedir um quadro a cada atualização da tela para sempre, e cada terminal é desenhado numa camada só (medido no Mac: com um ponto pulsando, de 21% para 4% de CPU; com saída contínua, de 27% para 13%).
- Renomear uma bancada com terminais abertos não a deixa mais "parada" na barra lateral: os agentes passam a atender pelo nome novo, e o cronômetro, os ganchos e o envio seguem funcionando, como no Swift.
- O pacote .deb abre a janela num Ubuntu mínimo: declara as bibliotecas gráficas (libEGL, GLES) que o app usa.
- A notificação do sistema volta a sair quando um agente termina ou precisa de você com o app em segundo plano: o app avisava sempre que estava na frente, e no macOS o pedido de permissão era recusado sem chegar a você (decisão 33).
- A barra lateral recolhida mostra o mesmo estado da aberta, e volta a ampulheta do Swift (⏳/⌛ revezando) de quem está em segundo plano esperando um vizinho, também no cabeçalho do card: antes a aberta contava esses como "em trabalho" e o trilho não mostrava nada (decisão 56).

## [2.0.0-alpha.1] - 2026-11-25

Primeira versão do app novo (Rust + Flutter), para teste: macOS e Linux. Não se atualiza sozinha; a próxima se instala à mão.

### Adicionado

- "Novo projeto…" no menu do workspace: dá nome, escolhe a pasta-mãe (sugere a que os projetos dele já dividem) e cria a pasta, com `git init` se quiser, sem sair do app (ADR-092).
- A gaveta de bancadas abre ao passar o mouse na faixa do trilho, à esquerda da bancada, e fecha ao tirar; clicar no botão a deixa aberta (decisão 44).
- App para Linux (x86_64 e arm64): AppImage, que se atualiza sozinho como no macOS, e .deb, que avisa da versão nova com o link; terminais, agentes, notificações e a janela de Processos (decisão 52).

### Alterado

- A janela Processos volta a ser uma janela própria do sistema, como no Egeon de hoje: dá para movê-la para fora do app ou para outra tela, e ela reabre onde estava (decisão 51).
- Ao abrir o app, os projetos que têm bancada aparecem abertos e no topo do workspace.
- A cor da bancada na moldura fica mais forte.
- Escolher uma bancada pela gaveta não a fecha mais; ela fecha pelo clique fora, pelo Esc, pelo ⌘/ ou quando o mouse sai.
- O trilho à esquerda mostra as bancadas ativas, na ordem da aba Ativas, em vez das abas abertas; ⌘1…⌘9 seguem essa lista.
- A janela perde a barra de título: a faixa de cima agora tem voltar e avançar (⌘[ ⌘]), a troca Canvas | Chat (só ícones, com o nome e o atalho na dica) e o caminho projeto / bancada, e arrasta a janela; a área da bancada ganha uma moldura com a cor dela. A faixa de abas sai da casca (decisão 45).
- A barra lateral vira a gaveta de bancadas: abre pelo trilho de bancadas à esquerda (cada bancada com as iniciais na cor dela e o estado), por cima do canvas ou ao lado no chat, fecha com Esc; ⌘K também a abre (decisão 46).
- A barra lateral ganha o visual novo: cabeçalho com Todas | Ativas (com o ponto de atenção), busca por bancada, projeto e workspace (⌘K a abre e foca) e "Novo"; as linhas mostram o estado em texto curto e, embaixo, o custo, e o ⋯ de cada nível abre um menu de vidro (salvar como template, copiar caminho do projeto…) (decisão 44).
- A barra lateral ganha o painel de filtros: mostrar só o que espera você, está em trabalho ou terminou, agrupar por workspace › projeto ou por última atividade, e ver um workspace só; o botão mostra quantos filtros estão ligados. O item arrastado ganha sombra (decisão 44).
- O canvas ganha o visual novo: fundo liso com grade de pontos, barra de ações em vidro (ferramentas, zoom, template e worktree, enquadrar), dica "Esc cancela" enquanto uma ferramenta de criar está ligada, e Esc desliga a ferramenta (decisão 44).
- No canvas, Shell e Terminal de agente são ferramentas separadas (o shell nasce na hora, sem formulário); o menu do agente mostra os componentes salvos com CLI, modelo e esforço; o menu Template ▾ salva ou atualiza o template; e a cor da bancada se troca por uma grade de 12 cores na barra. As ligações ficam cinza e a selecionada fica azul, com o rótulo do limite (decisão 44).
- Os cards do canvas ganham o visual novo: moldura com anel (agente na cor de identidade, "precisa de você" em laranja, maestro com faixa, etiqueta e anel maior), cabeçalho com o ponto de estado, caminho curto e ações; linha de controles do agente com modelo, esforço (com Automático no menu), ultracode e contexto (menus de vidro e o diálogo de limpar o contexto); o terminal passa para a fonte JetBrains Mono 14 e a paleta nova (decisão 44).
- O card web ganha a barra nova (voltar, avançar, recarregar, endereço no campo do tema e o perfil num menu), e a fila de prompts passa para as cores do tema, com o spinner na tarefa que o agente está fazendo (decisão 44).
- O chat ganha o visual novo: mensagem sua na bolha, respostas corridas com nome na cor do agente, capa de passos, diff lado a lado com número de linha e a conversa vazia com um convite. A coluna de participantes vai para a esquerda, a permissão (Permitir · Sempre · Negar) fica dentro do composer, e o composer vira um cartão de vidro com "Para <agente>" e os botões de / e @. No chat, o composer flutua sobre a conversa, no mesmo lugar do canvas. O composer também aparece embaixo do canvas, para falar com um agente sem sair dele; a hora e o custo de cada resposta ficam ao lado do nome, sempre à vista; e cada agente tem a mesma cor no canvas e no chat (decisões 44 e 45).
- O consumo da bancada vira um chip de vidro no canto, no canvas e no chat, com o cronômetro (trabalhando e esperando você) e o custo; o clique abre o painel com os tempos, o topo por agente e, em Por modelo, o total por tarifa, a tabela de preços e "Zerar cronômetro" (decisão 44).
- Os formulários (bancada, workspace, projeto, multi-projeto, worktree, terminal e agente) e os diálogos de confirmar, perguntar e avisar ganham o visual novo: janela de 440, campos, caixas, rádios e seleção do tema, Cancelar discreto e, nas ações que apagam, a lixeira em vermelho. A cor da bancada se escolhe na mesma grade de 12 cores (decisão 44).
- O trilho de bancadas ganha arrastar para reordenar e, no botão direito, "Fechar bancada" (a bancada segue rodando), além do ⌘W (decisão 45).
- A janela Processos ganha a tabela do tema: processo com o ponto de estado, a etiqueta "órfão", o nó na cor dele, PID e tempo, e o filtro Todos | Órfãos (decisão 44).
- O aviso de "você está na última versão" e os outros avisos de uma linha do app viram um aviso passageiro no pé da tela, e o de versão nova usa a caixa do tema (decisão 44).
- O aviso do shell e as cortinas "Um instante" e "Sem acesso à pasta" usam o visual novo, com vidro e os botões do tema (decisão 44).
- O card do maestro fica sempre amarelo — faixa no topo, cabeçalho tingido, nome, etiqueta "maestro", borda e brilho —, em vez da cor do agente (decisão 44).
- A fila de prompts usa os botões, o menu e a caixa "Automático" do tema (decisão 44).
- Noto Sans e JetBrains Mono vêm embutidas no app, que passa a abrir com o mesmo texto offline e em qualquer máquina (decisão 44).
- A gaveta de bancadas fica como no design: sem título nem ✕, uma linha só com as abas Todas | Ativas (sublinhado que desliza), buscar, filtrar, novo e recolher; cada bancada mostra todos os estados de uma vez ("1 terminou", "2 em trabalho") e o traço dela sobre o fio da árvore; o nome do projeto fica em destaque e o lugar dos selos de stack está reservado (decisão 44).
- A barra de ações usa o ícone de enquadrar da v3 (cantos com alvo); o menu de componentes pinta o nome na cor e mostra o esforço em português, o select de esforço do formulário de agente também, e o botão de limpar o contexto do card vira o ↻ da v3 (decisão 44).
- No trilho, o selo de pedidos no botão da gaveta fica menor, em pílula laranja, e o ponto verde de "terminou" também aparece na bancada que está na tela (decisão 45).
- A linha de controles do agente ganha fios entre os grupos e o ↻ de limpar o contexto (o Automático do esforço fica no menu dele); o card da fila mostra "Fila de prompts" (decisão 44).
- O card da fila mostra embaixo do título quantas tarefas esperam ("nada pendente", "2 pendentes"), como no Swift (decisão 44).
- O menu do workspace ganha "Recolher tudo", que fecha todos os projetos abertos dele (decisão 44).

### Corrigido

- Colar e copiar no terminal voltam a funcionar pelo ⌘V/⌘C e pelo menu Editar.
- Colar, copiar, selecionar tudo e desfazer (⌘V, ⌘C, ⌘A, ⌘Z) funcionam nos campos das janelas de formulário (nova bancada, terminal, workspace, renomear).
- Os menus da barra do macOS (o do app, Editar, Canvas…) não fecham mais sozinhos logo depois de abertos.
- Os cards de uma bancada não somem mais quando um agente fica aguardando um vizinho: o canvas ficava vazio até ele responder.
- O app de teste (dev) não liga mais ao app de uso por engano: build de depuração e o bundle "Dev" sempre usam a pasta do dev, mesmo quando o macOS perde a variável que os distinguia.
- O custo dos agentes em modelos que só o Claude Code instalado conhece (como o Fable 5.2) volta a ser calculado; o que já tinha sido contado sem preço ganha o valor, e o `pricing.json` editado vale sem reabrir o app (ADR-085).
- O modo de voz do Claude Code grava no terminal: o app pede o microfone ao macOS, como o Egeon de hoje; o navegador volta a abrir servidores locais (http://127.0.0.1).
- Ícone novo: a mão do maestro segurando os fios de vários terminais, flat e monocromático; o app de desenvolvimento ganha a mesma mão em branco sobre azul (decisão 44).
- Clicar num botão não deixa mais a borda de foco presa nele (abas Todas/Ativas, trilho, barra de ações e demais botões) (decisão 44).
- Em janela estreita a barra de ações do canvas não passa mais por baixo do chip de consumo (anda para a esquerda até o chip), o chat com a gaveta aberta não estoura, e a janela ganha um tamanho mínimo de 1000 × 600 (decisão 44).
- Os botões vermelho, amarelo e verde da janela ficam na mesma linha de voltar, avançar, Canvas | Chat e do caminho da bancada (decisão 45).
- O esforço do agente aparece em português na faixa do card e no menu (baixo, médio, alto, extra alto, máximo), como no design (decisão 44).

## [1.8.0] - 2026-11-04

### Adicionado

- A fila de prompts também no modo chat: a coluna ganhou a seção Filas, com o que está pendente e a pergunta em laranja; o clique abre a mesma lista num painel ao lado da conversa, com o composer funcionando e uma divisória para ajustar a largura, e "+ Nova fila" cria uma já ligada ao agente em foco (ADR-088).

### Alterado

- Na fila de prompts, cada tarefa agora é um texto corrido, sem título e notas separados, e o texto quebra sozinho em todo lugar, inclusive em "Nova tarefa…" e na resposta da thread: a lista mostra o texto inteiro, o clique deixa editar ali mesmo, Enter cria a próxima e ⇧Enter quebra linha; depois de enviada, a tarefa não muda mais, e a conversa segue pela thread; tarefas antigas têm título e notas juntados (ADR-088).
- No cabeçalho do agente, "auto" agora é uma pílula ao lado da barra de esforço: ligada, a barra aparece apagada no nível que o modelo usa; mexer na barra fixa o nível e desliga o auto. Não se confunde mais auto com um nível escolhido (ADR-090).
- No cabeçalho do agente, a faixa de modelo e esforço agora mostra o contexto em uso numa pizza com a porcentagem, que vai do verde ao vermelho conforme enche, e ganhou um ícone de limpeza, que limpa a conversa daquele agente depois de confirmar (ADR-091).

## [1.7.1] - 2026-10-31

### Corrigido

- Apagar a última bancada não traz mais de volta, na próxima abertura, as bancadas de um arquivo antigo (`sessions.json`), com os agentes delas subindo sozinhos.
- Sem nenhuma bancada, o aviso "Nenhuma bancada" não fica mais escrito por cima do workspace na barra lateral: aparece abaixo dele.

## [1.7.0] - 2026-10-30

### Adicionado

- O app avisa ao abrir quando há versão nova e atualiza com um clique; o menu ganhou "Procurar atualizações…" e "Atualizar automaticamente", que baixa sozinho e troca o app só quando você fechar, para nunca derrubar agentes. Cada versão vem com assinatura própria, conferida antes de instalar (ADR-089).
- O site explica, junto do botão de baixar, o passo para o macOS abrir o app, que ainda não tem assinatura da Apple.
- Fila de prompts, um tipo de nó novo na barra do canvas: uma lista de tarefas como no Things — cada tarefa é uma linha, e o clique abre ali mesmo para editar o título, escrever as notas e colar prints (⌘V, ou arrastar a imagem); "Nova tarefa…" no fim anota várias seguidas, uma por Enter; arrastar a linha muda a ordem. Ligue a fila a um agente arrastando o `+` da borda até ele e mande um a um — pelo botão de cada item ou no automático, que manda o próximo quando o agente termina o turno e espera enquanto ele pergunta algo a você. As imagens chegam ao Claude Code como anexo de verdade, não como caminho no texto. Cada tarefa é uma thread com o agente: ele marca a tarefa como feita, pergunta ou comenta por ela (`egeon task done|ask|note`), a pergunta aparece no cartão com a bolinha laranja e a fila espera você responder ali mesmo (ADR-088).

### Corrigido

- O build não roda mais `npm run dev` sem querer na pasta em que é feito.

## [1.6.0] - 2026-10-30

### Adicionado

- Consumo de tokens e custo por bancada: a barra lateral mostra quanto cada bancada já custou; no canvas, uma barra informativa sob a barra de ações mostra o custo, e o clique abre o detalhe — para onde foi o dinheiro (entrada, saída, cache escrito e cache lido), cada agente e cada modelo, e a tabela de preços; no chat, cada resposta diz quanto aquele turno custou e cada agente mostra o que já gastou. Os preços vêm do próprio Claude Code instalado e se atualizam com ele; o custo fica no preço do dia em que foi gasto — preço novo só vale dali para frente; exceções à mão em `pricing.json` (ADR-085).
- Cada bancada ganha uma cor sozinha, a menos usada entre as que existem: uma sombra esmaecida dessa cor contorna o canvas por dentro e um ponto dela acompanha o nome da bancada na barra de cima, que ficou maior, o card em que você está digitando e a bancada selecionada na barra lateral levam essa cor na borda, e a bolinha de "de pé" da barra lateral deixou de ser verde e passou a ser essa cor — dá para saber em que bancada você está antes de ler o nome (ADR-086).
- A cor da bancada se troca à mão: o clique na bolinha ao lado do nome (agora maior) ou "Cor da bancada…" no menu de contexto da barra lateral abre uma paleta de 24 cores em grade, com o nome de cada uma ao passar o mouse; a bolinha de "de pé" da barra lateral também cresceu (ADR-086).
- A última versão fica sempre no mesmo endereço, `releases/latest/download/EgeonDeck.zip`: toda release passa a trazer esse zip de nome fixo, além dos dois com a versão no nome.
- O site mostra a última versão publicada e a data dela, lidas da própria release, ao lado do botão de baixar.
- "Sobre o Egeon Deck", no topo do menu do app: mostra a versão instalada e o commit de que ela foi construída.
- O `/` no chat lista tudo o que o Claude Code oferece no terminal: os comandos embutidos (mais de 90, com os apelidos — `/cost` acha o `/usage`), as skills que vêm com ele (`/simplify`, `/loop`, `/code-review`, `/debug`…), as skills e os plugins da sua conta do claude.ai (`anthropic-skills:*`) e as skills das pastas acima do terminal até a raiz do repositório. A lista rola com a seta ou a roda do mouse, em vez de parar em oito linhas, e tem uma barra de busca no topo (clique ou ⌘F) que procura no nome e na descrição, com várias palavras em qualquer ordem — "pdf" acha também o que só cita PDF na descrição (ADR-087).

### Alterado

- O prompt de instalação do site agora pede sua autorização, antes de baixar qualquer coisa, para liberar o app da verificação do macOS, e só então remove a quarentena e confere se ela saiu: o app ainda não tem assinatura da Apple.
- A barra de ações do canvas passou para o topo, e embaixo dela uma barra informativa com o cronômetro e o custo da bancada; no chat os dois ficam embaixo da coluna de participantes. O cronômetro saiu de baixo do título, e o clique nele continua oferecendo zerar (ADR-085).
- O maestro sempre responde os pedidos de permissão dos outros terminais da bancada; a caixa "Aprova permissões do time" saiu do formulário (ADR-080).

### Corrigido

- Agente que respondeu a um pedido de outro não fica mais preso em "aguardando" quando você fala com quem pediu antes da resposta chegar (ADR-067).
- Agente que fecha o turno dizendo que terminou não fica mais na ampulheta só porque deixou um servidor ou túnel rodando em segundo plano — e quem esperava por ele é liberado (ADR-067).
- A limpeza automática de órfãos agora encerra o laço que relança um comando a cada queda (como um túnel `aws ssm` que se refaz sozinho): antes só o filho, sempre novo, entrava na conta, e o laço ficava de pé por dias (ADR-083).

## [1.5.0] - 2026-10-22

### Adicionado

- Janela **Processos…** (⌥⌘P) e `egeon ps`: tudo o que o Egeon lançou, por bancada e nó, com os processos órfãos — os que ficaram de pé depois que o terminal fechou — no topo, a idade de cada um e botões para encerrá-los; todo terminal, shell incluído, passa a marcar no ambiente de onde veio o que ele abre (ADR-083).
- App de desktop que um agente abriu — o Docker Desktop, por exemplo — fecha quando a bancada que o abriu é removida, se ninguém mais estiver usando: outra bancada ligada a ele, ou com container de pé no Docker, segura o app aberto e passa a ser quem o fecha. App que já estava aberto antes nunca é fechado (ADR-084).
- Limpeza automática de processos órfãos: a cada 10 minutos o Egeon encerra o que foi lançado por ele, ficou sem dono e tem mais de 1 hora — sem tocar no daemon do Claude Code nem em apps abertos por um agente, como o Docker Desktop. Desliga em "Limpar órfãos automaticamente", no menu do app, e se ajusta em `processes.json` (ADR-083).

### Corrigido

- Remover um terminal ou uma bancada agora encerra também o que o agente deixou rodando em segundo plano — servidor de desenvolvimento, testes, o navegador do Playwright —, que antes ficava de pé, órfão, por dias (ADR-083).
- O app aberto de dentro de um terminal do Egeon não passa mais o endereço daquele terminal para os shells que ele abre (ADR-083).

## [1.4.0] - 2026-10-22

### Adicionado

- O maestro pode aprovar as permissões do time: com "Aprova permissões do time" marcado no formulário dele, cada pedido de ferramenta dos outros agentes da bancada chega ao maestro, que permite ou nega pelo `egeon` — você continua vendo o pedido, vale quem responder primeiro, e toda resposta fica na trilha. Perguntas a você continuam só com você (ADR-080).
- A barra lateral ganhou duas abas: **Todas**, a árvore de workspaces de sempre, e **Ativas**, só as bancadas de pé, em cards soltos (nome, projeto e cronômetro, com o ícone do workspace à esquerda), da que rodou por último para a mais antiga, separadas entre as que rodaram nas últimas 24 horas e as paradas há mais que isso; quando a ordem muda, os cards deslizam até o lugar novo (ADR-082).
- No chat, digitar `/` no começo da mensagem abre a lista do que o Claude Code daquele terminal aceita — comandos embutidos, os seus, os do projeto, skills e plugins habilitados, com a descrição de cada um; digitar filtra, e Tab ou Enter completa (ADR-079).

### Alterado

- Na barra lateral, workspaces e projetos não ficam mais dentro de caixas, um dentro do outro: são separados por um fio, e só a bancada continua como card (ADR-082).
- A bancada em foco na barra lateral ganha fundo azulado e um contorno azul firme, parado; a borda de quem parou ficou mais lenta (6 s por volta) e agora anda pela borda em velocidade constante, sem disparar nas pontas do card.
- Projeto sem bancada não mostra mais a seta de abrir, e clicar nele oferece criar a primeira bancada; workspaces e projetos da barra lateral se realçam ao passar o mouse.
- O cronômetro da bancada conta as fases ao mesmo tempo: um agente esperando você não para mais o tempo de trabalho de quem segue trabalhando ao lado, e as fases em curso ficam todas acesas. Aguardar outro agente continua contando como trabalho, não como espera por você (ADR-078).
- O card no canvas que precisa de você (pergunta, permissão ou erro) ganha a mesma borda girando da bancada na barra lateral, em vez da borda laranja parada.

### Corrigido

- Terminal que publicou uma página do Claude e terminou o turno não fica mais preso em "⏳ em segundo plano" — o vigia de comentários que o Claude Code arma em cada publicação contava como trabalho de fundo, e o cronômetro seguia contando a bancada como trabalhando (ADR-081).
- Terminal que pediu permissão no meio do turno e depois terminou respondendo a outro agente não fica mais preso em "precisa de você" — antes o card seguia laranja e o cronômetro contava a bancada como esperando você, mesmo com o turno fechado em `ok` (ADR-074).

## [1.3.0] - 2026-10-20

### Adicionado

- Cronômetro da bancada na barra de cima e em cada bancada da barra lateral, no lugar do caminho da pasta (que agora aparece ao passar o mouse): quanto tempo ela passou **trabalhando** (martelo, ciano), **esperando você** (mão, laranja) e **em erro** (sinal de parada, vermelho), com a fase em curso em destaque e o tempo em minuto e segundo (`01:18`, a hora entrando quando passa de 60 min). Conta só enquanto há algo acontecendo, sobrevive a fechar o app e a renomear, recomeça ao limpar a bancada, e clicar nele oferece **Zerar cronômetro** (ADR-074).
- Agente Claude que para por erro da API não fica mais parado esperando um "oi": erro passageiro (sobrecarga, servidor) tenta de novo sozinho em 30 s, 2 min e 5 min, e limite de uso em 2, 10 e 30 min — o card mostra "⟳ tentando de novo às 16:32 (2/3)" e o clique nele oferece **Tentar agora** e **Cancelar tentativa**. Erro sem volta (login, cobrança, pedido inválido) ou tentativas esgotadas param e chamam você, com **bolinha vermelha** no chat, borda e notificação (ADR-072).
- Links no modo chat são clicáveis e abrem no navegador: URL solta (`https://…`) e link de Markdown (`[documentação](https://…)`, que mostra só o rótulo), nas respostas dos agentes e nas suas mensagens.
- Agente Claude numa worktree nova não pergunta mais se você confia na pasta nem pede os imports externos do CLAUDE.md, quando o repositório de origem já foi aceito: a worktree herda as respostas — inclusive a pasta do multi-projeto, que junta vários repositórios e só herda se todos foram aceitos (ADR-071).
- Bancada cuja pasta o macOS não deixa ler (Documentos, Mesa, Transferências) pede o acesso de novo sozinha ao abrir; se continuar sem, fica travada com o aviso e os botões **Abrir Ajustes** e **Pedir de novo**, e destrava sozinha — subindo os agentes — assim que você libera. Antes o agente caía com "low max file descriptors" (ADR-070).
- Um agente pode mandar comando do CLI para outro (`/clear`, `/compact`, `/model sonnet`) pelo `egeon send`: o vizinho recebe antes um aviso dizendo quem vai mandar o quê, e o comando roda no terminal dele (ADR-069).
- Notificação do macOS, com som, quando um agente precisa de você ou termina, com o Egeon Deck fora da frente — "A bancada X precisa de você" ou "A bancada X já terminou o serviço", com o terminal e o que está esperando embaixo; clicar abre a bancada; nasce no estilo alerta, que fica na tela até você fechar (troca-se em Ajustes › Notificações). Segundo plano e "aguardando vizinho" não notificam.
- A bancada que terminou ganha a mesma borda girando, em verde, na barra lateral, na pastilha do trilho e na aba; o laranja de "precisa de você" tem prioridade sobre ela.
- Perguntas do agente com opções (a ferramenta de pergunta do Claude Code) aparecem no chat com as opções como botões, e a resposta vai direto para ele; o Claude passa a ser orientado a perguntar assim (ADR-068).
- Pedidos de permissão aparecem no chat, acima da caixa de mensagem, com o comando que o agente quer rodar e os botões **Permitir**, **Sempre** e **Negar**; responder no terminal continua valendo, e o pedido some do chat (ADR-068).

### Alterado

- O único limite de conversa entre agentes passou a ser o da aresta (o "↻" da ligação): saiu o teto de visitas da bancada, junto com o item "Limite de conversa entre agentes…" do menu. E a fila de mensagens esperando leitura num agente passou a contar por remetente, com o mesmo limite da aresta — antes eram 5 por destino, de quem fosse, e um maestro com time grande tinha respostas recusadas (ADR-077).
- Cada bancada na barra lateral virou um card — fundo e contorno próprios, mais alto e com espaço entre um e outro —, com o nome em cima e o cronômetro embaixo.
- O agente que acionou outro e parou esperando a resposta não apita mais nem fica "terminou": o card mostra **⏳ aguardando <vizinho>** até a resposta chegar, ou "terminou" quando o vizinho encerra sem responder (ADR-067).
- O card do maestro não tem mais o `+` de puxar ligação: ele já alcança todos os terminais da bancada (ADR-066).
- A bancada que precisa de você ganha uma borda laranja que gira devagar — na barra lateral, na pastilha do trilho e na aba —, no lugar do aro parado: chama o olho sem piscar. Com "reduzir movimento" do sistema, fica só a borda.
- A ampulheta de "em segundo plano" passa a vir do próprio Claude Code — o que ainda está rodando de fundo —, e não mais do marcador que o agente lembra de escrever (ADR-067).

### Corrigido

- As bancadas da barra lateral não piscam mais ao clicar num projeto (ou em qualquer coisa que redesenhe a barra): o cronômetro, o indicador de atividade e a borda já aparecem no lugar, em vez de surgirem um instante depois.
- O app não cai mais, sem aviso e sem relatório, quando quem chamou o socket de controle desiste antes da resposta — o gancho do agente com o app ocupado por mais de 1 s, ou um agente interrompido no meio de um `egeon send`. Era a queda repetida em bancadas com muitos agentes (morte por SIGPIPE).
- `egeon send` e `egeon peek` voltam a aceitar só o id do vizinho da mesma bancada (`testador` em vez de `testes-bancada/testador`), como o manual diz.
- Renomear um terminal ou marcá-lo como maestro pelo formulário não abre mais uma conversa nova: o agente reinicia e retoma a mesma conversa (desde que o CLI e a pasta sejam os mesmos). O ultracode e o endereço de nó web também não se perdem mais ao aplicar o formulário.
- ⌘-clique em caminho relativo no terminal abre o arquivo mesmo com a pontuação da frase grudada (`docs/a.md.`, `(README.md)`), e passa a funcionar também em nome solto, sem barra (`README.md`, `main.swift:42`), quando o arquivo existe na pasta do terminal.

### Removido

- O **VSCode** no canvas (nó de editor, o code-server): sai o card, a ferramenta da barra e o item **Novo VSCode** do menu — **Novo web** passa a ser ⌘3. O app não sobe mais o code-server, e bancadas e templates salvos com card de editor abrem sem ele (ADR-076).
- A extensão **Egeon Spec** do editor (code-server): o preview de markdown com comentário inline e o botão **Request changes** que mandava os comentários ao agente. O `.md` volta a abrir como texto no editor, e a extensão que as versões anteriores instalaram é apagada no arranque (ADR-075).
- O modo **mosaico** saiu: a bancada tem canvas e chat, e o chat passou para ⌥⌘2. Bancada que estava em mosaico abre no canvas (ADR-073).


## [1.2.0] - 2026-10-06

### Adicionado

- Terminal **maestro**: marque "Maestro" no formulário de um agente e ele monta a bancada sozinho — cria terminais, escolhe CLI, modelo, esforço, papel e regras de cada um, liga as arestas e define as regras da bancada, tudo num plano validado inteiro antes de aplicar (`egeon bench`, `egeon models`, `egeon plan`, `egeon apply`) (ADR-066).
- O maestro é o mestre da bancada: alcança todo terminal e recebe a resposta de todos sem setas no canvas — as setas ficam para quem conversa entre si (ADR-066).
- O maestro abre terminais normais — servidor de dev, watcher, log — com o comando de cada um, roda comandos neles com `egeon send` e lê a saída com `egeon peek` (ADR-066).
- Quando o maestro monta ou desmonta o time, os cards se arrumam sozinhos: ele fica onde você o pôs, os agentes à direita seguindo as setas (quem recebe vai para a direita, no meio de quem manda; quem conversa nos dois sentidos fica empilhado), com espaço para as setas, e os shells embaixo. Ele também move e redimensiona qualquer terminal (ADR-066).
- O card do maestro é dourado — borda mais grossa, título e controles — e o cabeçalho mostra "· maestro" (ADR-066).
- Skill `egeon-maestro` para o Claude Code (e `egeon guide` para os outros CLIs): o manual de como desenhar uma bancada — quando vale um time, topologias, modelo e esforço por papel, como escrever papel e regras, limites de conversa e o formato do plano (ADR-066).

### Corrigido

- A ligação entre dois cards um embaixo do outro não dá mais a volta inteira por baixo para entrar pela esquerda: ela desce reta da base do de cima ao topo do de baixo, e os controles dela (direção, limite, remover) aparecem centrados no meio da linha.
- Remover uma bancada apagando as worktrees não congela mais o app: o git e o disco trabalham em segundo plano, a bancada mostra "removendo…" na barra lateral e uma cortina por cima até sair da lista, e as outras bancadas seguem usáveis enquanto isso.

## [1.1.1] - 2026-10-01

### Corrigido

- A faixa "Copiando o que o git não versiona…" não fica mais presa na tela quando outra bancada é removida (ou a lista muda) durante a cópia: ela é apagada na bancada que pediu, pelo id, e não pela posição na lista.

## [1.1.0] - 2026-10-01

### Adicionado

- Multi-projetos no formulário do workspace: dê um nome e escolha algumas das pastas; a bancada dele abre todas juntas numa pasta só, e em worktree cria a mesma branch em cada repositório, lado a lado — ou uma branch própria no repo que você quiser, sem mudar a pasta (ADR-065).
- O seletor de modelo mostra os modelos pelo nome ("Opus 5.5", "Fable 5.1"), lidos do Claude Code instalado — atualizar o CLI atualiza a lista; versões anteriores ficam num submenu e os apelidos seguem disponíveis como "sempre o mais recente" (ADR-064).
- O slider de esforço mostra só os níveis que o modelo aceita, com o "auto" dizendo o padrão dele (ex.: "auto (medium)"); modelo sem esforço deixa o slider desligado (ADR-064).
- A faixa de modelo e esforço só aparece quando há o que escolher: Codex e Gemini, sem lista de modelos no `agents.json`, ficam com o cabeçalho de antes (ADR-064).
- Botão de ultracode na faixa do cabeçalho, independente do nível de esforço; também por `/model?target=…&ultracode=on|off` (ADR-064).
- Modelo e esforço (`--effort`: low · medium · high · xhigh · max) numa faixa própria no cabeçalho do card de agente, embaixo do nome: o esforço é um slider com uma marca por nível (a primeira é o auto, o padrão do modelo), que também responde à rolagem e só aplica 1s depois de você soltar. Também no formulário e por `/model?target=…&effort=…`; trocar reinicia o terminal e a conversa continua (ADR-064).

### Alterado

- Copiar para a worktree nova o que o git não versiona ficou uns 6× mais rápido: cada entrada (ex.: `node_modules`) é clonada inteira de uma vez no APFS, em vez de arquivo por arquivo, e sem pausa entre os repositórios — `nexus-web-app` + `nexus-backend` de ~21 s para ~3 s. Quem personalizou o `worktree-copy.sh` continua com o script dele.
- Bancada de multi-projeto só nasce em worktree: o + do multi-projeto abre direto o formulário de worktree, e "Nova bancada…" não aparece para ele (ADR-065).
- Modelo, esforço e ultracode ficam numa barra à parte embaixo do cabeçalho do card, com fundo próprio e o rótulo em cima de cada controle (ADR-064).
- Terminal novo sugere a configuração do CLI (ex.: `~/.claude-agro`) escolhida por último naquele workspace; escolher o padrão apaga a lembrança. O padrão aparece pelo caminho que o CLI usa sem configuração (`~/.claude`, `~/.codex`), não mais como "padrão da CLI".
- Formulário de terminal refeito: Shell e Agente viram abas, e os campos seguem a aba — shell tem nome, comando e pasta; agente tem CLI em radios, modelo e esforço, configuração (popup com as descobertas, e um + ao lado do título para outra), pasta, e papel e regras lado a lado. Campo que o CLI não tem não aparece.
- A pasta do terminal é uma lista de radios — root e as subpastas da bancada que são repositório (em multi-projeto, cada repo), sempre relativas —, com um + ao lado do título para outra pasta (ADR-065).

### Corrigido

- Abrir o chat de uma bancada com histórico longo não carrega mais centenas de mensagens de uma vez: a descida animada até o fim passava pelo topo e disparava o "carregar mais" a cada quadro; agora entram só as 60 do fim (ADR-045).
- O comando de um terminal shell agora é guardado: antes ele se perdia ao salvar como componente e ao editar o terminal.
- Depois de trocar de modelo, o seletor do cabeçalho não mostra mais o modelo antigo (ex.: "haiku (fable)") até o novo responder: só conta resposta dada depois do arranque atual.
- Trocar de bancada pelo teclado (⌘1…⌘9, ⌘]/⌘[, ⌘→/⌘←) não apaga mais a ampulheta de "em segundo plano" do terminal que estava focado: atalho do app deixou de contar como você digitando nele (ADR-063).

## [1.0.0] - 2026-09-28

Primeira versão estável. Consolida tudo o que existe até aqui: um canvas macOS em
que cada nó é uma ferramenta de trabalho real, feito para dirigir vários agentes de
IA em paralelo.

### Adicionado

#### Canvas e vistas
- Canvas infinito com quatro tipos de nó: editor (code-server), terminal, terminal
  com agente de IA e navegador. O canvas cresce quando se arrasta ou rola além da
  borda, e um botão enquadra todos os nós.
- Três vistas dos **mesmos** nós, sem reiniciar processo: canvas, mosaico (arranjo
  arrastável) e chat, com ⌥⌘1/2/3 (ADR-016, ADR-023, ADR-029).
- Barras flutuantes em vidro; a barra lateral recolhe com ⌘/ (ADR-025).
- Mão do ponteiro em tudo que responde a clique (ADR-048).

#### Organização do trabalho
- Hierarquia workspace → projeto → bancada, com foto ou inicial no workspace,
  reposicionamento por arrasto nos três níveis, selos de contagem e gaveta para
  projetos guardados (ADR-043, ADR-051, ADR-052).
- Abas com as bancadas abertas no topo, com os mesmos badges da barra lateral.
  Fechar a aba não encerra a bancada. Arrastar reordena; ⌘1…⌘9, ⌘]/⌘[, ⌘→/⌘← e ⌘W
  navegam; a faixa volta no arranque (ADR-061, ADR-062).
- Worktree git por bancada e por terminal, e remover a bancada oferece apagar as
  worktrees dela (ADR-017, ADR-018, ADR-021).
- Templates de bancada e de nó, com componente de nó independente de CLI
  (`byAgent`) (ADR-057).

#### Agentes
- Agente plugável por `~/.egeon/agents.json`, com `claude`, `codex`, `opencode` e
  `gemini` já configurados (ADR-009).
- Prompt injetado na sessão viva do CLI, com fila por terminal (ADR-007).
- Estado de cada terminal pelos ganchos do CLI: preparando, trabalhando,
  ⏳ em segundo plano, terminou (verde) e precisa de você (laranja, com som)
  (ADR-024, ADR-034).
- Protocolo de fim de turno pedido ao modelo: `[[ED:ok]]`, `[[ED:ask]]` e
  `[[ED:wait]]` (ADR-011, ADR-063).
- Modelo por nó, trocado pelo cabeçalho, que mostra o modelo literal em uso; trocar
  reinicia o processo e retoma a conversa (ADR-035).
- Papel e regras separados, com regra da bancada somada à do nó, entrando depois do
  papel no system prompt (ADR-056).
- A conversa de cada agente sobrevive a rebuild e reinício do app (ADR-014).

#### Coordenação entre agentes
- Arestas desenhadas no canvas dizem quem pode acionar quem; o par nasce
  bidirecional (ADR-012, ADR-028).
- Comando `egeon` dentro dos terminais: `peers`, `send`, `status`, `peek` e
  `trace`. A identidade de quem chama vem do pid da conexão, nunca do texto
  (ADR-040, ADR-054).
- Guardas de cadeia fora do prompt: aresta obrigatória, `maxSends` por aresta,
  `maxVisits` por bancada e teto de fila (ADR-012).
- Skill `egeon` publicada no Claude Code, para que "pede pro fulano" acione o
  vizinho em vez de um subagente; mensagens chegam com o envelope `[ED]`, e quem
  recebe responde ao remetente (ADR-054, ADR-055, ADR-058).

#### Chat
- Modo chat da bancada: participantes com cor e estado, composer com `@menção`,
  linha do tempo plana e turno ao vivo lido do transcript (ADR-039, ADR-042).
- Passos de ferramenta recolhidos, agrupados numa capa que aprofunda ao clique; diff
  lado a lado sempre visível; leitura com realce por linguagem (ADR-041, ADR-044,
  ADR-046, ADR-049, ADR-050, ADR-053).
- Histórico persistido pelo app por bancada, e "Limpar a bancada", que espera os
  agentes e arquiva chat e trilha (ADR-037, ADR-059).

#### Trilha da bancada
- `egeon trace` grava um Markdown por bancada, carimbado com quem, CLI, modelo e
  conversa; o shell registra os comandos sozinho (ADR-036).

#### Terminal
- Arrastar arquivo para o terminal cola o caminho; imagem vira anexo no Claude Code
  (ADR-026).
- ⌘-clique em caminho de arquivo ou URL abre, com sublinhado e mão ao passar o
  mouse; ⌘-clique no caminho do card abre a pasta no Finder.
- Voz pelo CLI dentro do terminal, com o microfone pedido pelo app (ADR-027).

#### Editor
- code-server embutido no canvas (ADR-003) e extensão própria de review inline de
  Markdown, com comentários ancorados em conteúdo (ADR-004, ADR-005, ADR-005b).

#### Operação
- Socket de controle HTTP em `~/.egeon/sock`, que é como se dirige e se testa o app
  de fora.
- Dois flavors que convivem, estável e dev, com config, socket, log e porta próprios
  (ADR-015, ADR-033).
- `install.sh`, `dist.sh` (zip universal e arm64) e `cert.sh` (identidade de
  assinatura estável).

### Corrigido
- O fim de turno não é mais lido cedo demais quando o gancho `Stop` chega antes da
  última linha do transcript, o que deixava o card em "terminou" (ADR-063).
- Limpar a bancada espera os agentes assentarem antes de arquivar (ADR-059).
- Remoção de worktree em que o git desiste no meio não é mais dada como falha
  (ADR-060).

## [0.4.0] - 2026-08-26

Pré-release.

### Adicionado
- Modo chat: participantes, composer estilo Slack, envio real e respostas dos
  agentes.
- Trilha da bancada com `egeon trace`, e histórico do chat persistido com
  "Limpar a bancada".
- Modelo por nó de agente, com o modelo literal no cabeçalho.
- Estado "preparando" até o `SessionStart` do CLI.
- Linha de ida e volta entre agentes com ponta nas duas extremidades.
- Arrastar arquivo para o terminal.

### Corrigido
- Uma segunda instância do mesmo flavor não sobe mais.
- O socket de controle confere se continua dono do arquivo dele.
- O `install.sh` instala só em `/Applications` e denuncia cópias gêmeas.

## [0.2.0] - 2026-08-18

### Adicionado
- Primeiro empacotamento para distribuição: zip universal e zip arm64.

## [0.1.0] - 2026-08-18

Primeira versão para passar adiante (tag `v0`).

### Adicionado
- Canvas infinito com nós de editor, terminal, agente de IA e navegador.
- Canvas e mosaico como duas vistas dos mesmos nós.
- Worktree por sessão e por terminal.
- Ligações entre agentes com quatro guardas, e `egeon peers` / `egeon send`.
- Aviso de "terminou" e "precisa de você" vindo do gancho do CLI.
- Socket de controle em `~/.egeon/sock`.

[Unreleased]: https://github.com/JulioRennan/egeon-deck/compare/v1.8.0...HEAD
[1.8.0]: https://github.com/JulioRennan/egeon-deck/compare/v1.7.1...v1.8.0
[1.7.1]: https://github.com/JulioRennan/egeon-deck/compare/v1.7.0...v1.7.1
[1.7.0]: https://github.com/JulioRennan/egeon-deck/compare/v1.6.0...v1.7.0
[1.6.0]: https://github.com/JulioRennan/egeon-deck/compare/v1.5.0...v1.6.0
[1.5.0]: https://github.com/JulioRennan/egeon-deck/compare/v1.4.0...v1.5.0
[1.4.0]: https://github.com/JulioRennan/egeon-deck/compare/v1.3.0...v1.4.0
[1.3.0]: https://github.com/JulioRennan/egeon-deck/compare/v1.2.0...v1.3.0
[1.2.0]: https://github.com/JulioRennan/egeon-deck/compare/v1.1.1...v1.2.0
[1.1.1]: https://github.com/JulioRennan/egeon-deck/compare/v1.1.0...v1.1.1
[1.1.0]: https://github.com/JulioRennan/egeon-deck/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/JulioRennan/egeon-deck/compare/v0.4...v1.0.0
[0.4.0]: https://github.com/JulioRennan/egeon-deck/compare/v0.2...v0.4
[0.2.0]: https://github.com/JulioRennan/egeon-deck/compare/v0...v0.2
[0.1.0]: https://github.com/JulioRennan/egeon-deck/releases/tag/v0
