//! O git da tarefa contra repositórios de verdade, numa pasta temporária.

use super::super::model::{Cast, Place, Site};
use super::*;
use crate::runtime::fakes::RealRunner;

struct Lab {
    git: Git,
    dir: tempfile::TempDir,
}

impl Lab {
    fn new() -> Self {
        let lab = Lab {
            git: Git::inheriting(),
            dir: tempfile::tempdir().unwrap(),
        };
        let app = lab.path("app");
        std::fs::create_dir_all(&app).unwrap();
        lab.go(&app, &["init", "-q", "-b", "main"]);
        lab.sign(&app);
        lab.commit("app", "a.rs", "um\n");
        lab
    }

    /// O mesmo, com a `main` num servidor.
    fn served() -> Self {
        let lab = Lab::new();
        let (app, server) = (lab.path("app"), lab.path("servidor"));
        lab.go(&app, &["clone", "-q", "--bare", &app, &server]);
        lab.go(&app, &["remote", "add", "origin", &server]);
        lab.go(&app, &["fetch", "-q", "origin"]);
        lab.go(&app, &["remote", "set-head", "origin", "main"]);
        lab
    }

    /// Outra pessoa, com a cópia dela do servidor.
    fn colleague(&self) -> String {
        let path = self.path("colega");
        if !Path::new(&path).exists() {
            let server = self.path("servidor");
            self.go(&self.path("app"), &["clone", "-q", &server, &path]);
            self.sign(&path);
        }
        self.go(&path, &["pull", "-q", "origin", "main"]);
        path
    }

    fn sign(&self, dir: &str) {
        self.go(dir, &["config", "user.email", "teste@exemplo.com"]);
        self.go(dir, &["config", "user.name", "Teste"]);
        self.go(dir, &["config", "commit.gpgsign", "false"]);
    }

    fn path(&self, name: &str) -> String {
        self.dir.path().join(name).to_string_lossy().into_owned()
    }

    fn go(&self, dir: &str, args: &[&str]) -> String {
        run(&self.git, args, dir).unwrap()
    }

    fn write(&self, name: &str, file: &str, text: &str) {
        std::fs::write(Path::new(&self.path(name)).join(file), text).unwrap();
    }

    fn read(&self, name: &str, file: &str) -> Option<String> {
        std::fs::read_to_string(Path::new(&self.path(name)).join(file)).ok()
    }

    fn commit(&self, name: &str, file: &str, text: &str) {
        self.write(name, file, text);
        let dir = self.path(name);
        self.go(&dir, &["add", "."]);
        self.go(&dir, &["commit", "-q", "-m", &format!("muda {file}")]);
    }

    /// A worktree da tarefa, saída de `from`.
    fn task(&self, from: &str) -> Site {
        let (root, path) = (self.path("app"), self.path("tarefa"));
        self.go(
            &root,
            &["worktree", "add", "-q", "-b", "duo/chat", &path, from],
        );
        let current = service::current_branch(&self.git, &root).unwrap();
        let (base, remote) = main_line::find(&self.git, &root, &current);
        Site {
            workbench: "w".into(),
            branch: "duo/chat".into(),
            base: base.clone(),
            places: vec![Place {
                root,
                path,
                base,
                remote,
                since: None,
            }],
            cast: Cast::default(),
        }
    }

    fn refresh(&self, site: &Site) -> Site {
        refresh(&self.git, &RealRunner, site.clone())
    }

    /// O pull request entrou como um commit só, e a branch dele foi apagada.
    fn squash_on_server(&self) {
        let colleague = self.colleague();
        let server = self.path("servidor");
        self.go(&self.path("tarefa"), &["push", "-q", "origin", "duo/chat"]);
        self.go(&colleague, &["fetch", "-q", "origin", "duo/chat"]);
        self.go(&colleague, &["merge", "-q", "--squash", "FETCH_HEAD"]);
        self.go(&colleague, &["commit", "-q", "-m", "Chat (#7)"]);
        self.go(&colleague, &["push", "-q", "origin", "main"]);
        self.go(&server, &["branch", "-q", "-D", "duo/chat"]);
    }
}

#[test]
fn entrega_sem_commit_ou_com_sobra_volta() {
    let lab = Lab::new();
    let site = lab.task("main");
    assert_eq!(inspect(&lab.git, &site, false), Err(Undelivered::Empty));
    lab.commit("tarefa", "LEIAME.md", "oi\n");
    let seen = inspect(&lab.git, &site, false).unwrap();
    assert_eq!((seen.files, seen.touches_code), (1, false));
    lab.write("tarefa", "a.rs", "dois\n");
    let loose = Undelivered::Loose(site.places[0].path.clone());
    assert_eq!(inspect(&lab.git, &site, false), Err(loose));
    lab.commit("tarefa", "a.rs", "dois\n");
    let seen = inspect(&lab.git, &site, false).unwrap();
    assert_eq!((seen.files, seen.touches_code), (2, true));
    std::fs::remove_dir_all(&site.places[0].path).unwrap();
    let gone = inspect(&lab.git, &site, false).unwrap_err().to_string();
    assert!(gone.contains("não existe mais"), "{gone}");
}

#[test]
fn entra_na_principal_so_com_o_commit_conferido() {
    let lab = Lab::new();
    let site = lab.task("main");
    lab.commit("tarefa", "a.rs", "dois\n");
    let seen = inspect(&lab.git, &site, false).unwrap();
    lab.commit("tarefa", "b.rs", "depois\n");
    let refused = join(&lab.git, &site, &seen.commit, "Chat").unwrap_err();
    assert!(matches!(refused, Refused::Bench(why) if why.contains("mudou depois")));

    // Mudança sua no mesmo arquivo seria perdida ou travaria no meio.
    let seen = inspect(&lab.git, &site, false).unwrap();
    lab.write("app", "a.rs", "seu\n");
    let refused = join(&lab.git, &site, &seen.commit, "Chat").unwrap_err();
    assert!(matches!(refused, Refused::You(why) if why.contains("a.rs")));
    lab.go(&lab.path("app"), &["checkout", "a.rs"]);

    // Em outro arquivo ela fica como está, e a tarefa entra.
    lab.commit("app", "seu.rs", "um\n");
    lab.go(&lab.path("tarefa"), &["merge", "-q", "main"]);
    let seen = inspect(&lab.git, &site, false).unwrap();
    lab.write("app", "seu.rs", "dois\n");
    let joined = join(&lab.git, &site, &seen.commit, "Chat");
    assert_eq!(joined, Ok(Joined::Done));
    assert_eq!(lab.read("app", "a.rs").unwrap(), "dois\n");
    assert_eq!(lab.read("app", "seu.rs").unwrap(), "dois\n");
}

/// D32: o que vai entrar é o que foi conferido, já com o que entrou antes.
#[test]
fn a_principal_que_andou_tem_de_ser_trazida_antes() {
    let lab = Lab::new();
    let site = lab.task("main");
    lab.commit("tarefa", "b.rs", "da tarefa\n");
    let seen = inspect(&lab.git, &site, false).unwrap();
    lab.commit("app", "c.rs", "da principal\n");
    let behind = |conflicts: Option<&str>| Refused::Behind {
        base: "main".into(),
        conflicts: conflicts.map(str::to_owned),
    };
    let refused = join(&lab.git, &site, &seen.commit, "Chat").unwrap_err();
    assert_eq!(refused, behind(None));
    let why = inspect(&lab.git, &site, false).unwrap_err().to_string();
    assert!(why.contains("git merge main"), "{why}");

    lab.commit("tarefa", "c.rs", "outra coisa\n");
    let head = head(&lab.git, &site).unwrap();
    let refused = join(&lab.git, &site, &head, "Chat").unwrap_err();
    assert_eq!(refused, behind(Some("c.rs")));
    assert!(
        !dirty(&lab.git, &lab.path("app")).unwrap(),
        "nada pela metade"
    );

    let _ = run(&lab.git, &["merge", "main"], &lab.path("tarefa"));
    lab.commit("tarefa", "c.rs", "as duas\n");
    let seen = inspect(&lab.git, &site, false).unwrap();
    assert_eq!(
        join(&lab.git, &site, &seen.commit, "Chat"),
        Ok(Joined::Done)
    );
}

/// D39: a pasta do projeto está em outra branch, e nem por isso a tarefa sai
/// dela ou volta para ela.
#[test]
fn com_a_pasta_em_outra_branch_a_tarefa_sai_da_principal_e_volta_para_ela() {
    let lab = Lab::new();
    let app = lab.path("app");
    lab.go(&app, &["checkout", "-q", "-b", "feature/cards"]);
    lab.commit("app", "cards.rs", "pela metade\n");
    lab.write("app", "a.rs", "sem commit\n");
    let site = lab.task("main");
    assert_eq!(site.base, "main");
    assert_eq!(lab.read("tarefa", "cards.rs"), None);
    lab.commit("tarefa", "a.rs", "dois\n");
    let seen = inspect(&lab.git, &site, false).unwrap();
    assert_eq!(
        join(&lab.git, &site, &seen.commit, "Chat"),
        Ok(Joined::Done)
    );
    // A sua pasta não saiu do lugar, nem perdeu o que não tinha commit.
    let branch = service::current_branch(&lab.git, &app);
    assert_eq!(branch.as_deref(), Some("feature/cards"));
    assert_eq!(lab.read("app", "a.rs").unwrap(), "sem commit\n");
    assert_eq!(lab.go(&app, &["show", "main:a.rs"]), "dois");
    let parents = lab.go(&app, &["rev-list", "--parents", "-1", "main"]);
    assert_eq!(parents.split(' ').count(), 3, "merge de verdade: {parents}");
}

/// D39: a principal daqui ficou meses atrás; vale a do servidor.
#[test]
fn a_tarefa_sai_do_que_esta_no_servidor() {
    let lab = Lab::served();
    let app = lab.path("app");
    lab.go(&app, &["checkout", "-q", "-b", "feature/cards"]);
    let colleague = lab.colleague();
    lab.commit("colega", "novo.rs", "da colega\n");
    lab.go(&colleague, &["push", "-q", "origin", "main"]);

    let place = |lab: &Lab| main_line::find(&lab.git, &app, "feature/cards");
    assert_eq!(place(&lab), ("main".to_owned(), true));
    main_line::fetch(&lab.git, &RealRunner, &app, "feature/cards");
    let site = lab.task("origin/main");
    assert_eq!(lab.read("tarefa", "novo.rs").unwrap(), "da colega\n");
    assert!(site.places[0].remote);

    // A que tem commit seu que ainda não subiu é a que vale: você junta aqui.
    lab.go(&app, &["checkout", "-q", "main"]);
    lab.commit("app", "meu.rs", "só aqui\n");
    assert_eq!(place(&lab), ("main".to_owned(), false));
    // Projeto em que se trabalha na `develop` sai da `develop`.
    lab.go(&app, &["checkout", "-q", "-b", "develop"]);
    let develop = main_line::find(&lab.git, &app, "develop");
    assert_eq!(develop, ("develop".to_owned(), false));
}

/// D39 e D40: quem leva ao servidor é a bancada, e entrou quando o git mostra,
/// também com o pull request num commit só e a branch apagada.
#[test]
fn com_servidor_quem_leva_e_a_bancada_e_o_git_diz_quando_entrou() {
    let lab = Lab::served();
    let site = lab.task("origin/main");
    let settle = |site: &Site, accepted: Option<&str>| settle(&lab.git, site, accepted, false);
    assert_eq!(settle(&site, None), Err(Undelivered::Empty));

    lab.commit("tarefa", "a.rs", "dois\n");
    let Ok(Settled::Clean(seen)) = settle(&site, None) else {
        panic!("falta entrar");
    };
    let joined = join(&lab.git, &site, &seen.commit, "Chat");
    assert_eq!(joined, Ok(Joined::ByBench));
    assert!(!landed(&lab.git, &site, &seen.commit));

    lab.squash_on_server();
    // Antes de perguntar ao servidor, aqui ainda não se sabe.
    assert!(!landed(&lab.git, &site, &seen.commit));
    let site = lab.refresh(&site);
    assert!(landed(&lab.git, &site, &seen.commit));
    assert_eq!(settle(&site, None), Ok(Settled::Entered));
    let joined = join(&lab.git, &site, &seen.commit, "Chat");
    assert_eq!(joined, Ok(Joined::Done));

    // A worktree e a branch já foram apagadas aqui também.
    let app = lab.path("app");
    let path = site.places[0].path.clone();
    lab.go(&app, &["worktree", "remove", "--force", &path]);
    lab.go(&app, &["branch", "-q", "-D", "duo/chat"]);
    assert!(landed(&lab.git, &site, &seen.commit));
    let settled = settle(&site, Some(&seen.commit));
    assert_eq!(settled, Ok(Settled::Entered));
}

/// D40: trazer a principal para a branch não é ter feito a tarefa.
#[test]
fn so_trazer_o_que_entrou_nao_conta_como_feito() {
    let lab = Lab::new();
    let site = lab.task("main");
    lab.commit("app", "c.rs", "da principal\n");
    lab.go(&lab.path("tarefa"), &["merge", "-q", "main"]);
    assert_eq!(
        settle(&lab.git, &site, None, false),
        Err(Undelivered::Empty)
    );
    lab.write("tarefa", "a.rs", "sem commit\n");
    let settled = settle(&lab.git, &site, None, false);
    assert!(matches!(settled, Err(Undelivered::Loose(_))));
}

/// D40: parada no meio, o arquivo que ela acabou de criar também falta guardar.
#[test]
fn arquivo_novo_fora_do_git_nao_se_perde_ao_fechar_no_meio() {
    let lab = Lab::new();
    lab.write("app", "anotacoes.txt", "suas\n");
    let site = lab.task("main");
    let midway = || settle_midway(&lab.git, &site, None, false);
    let inside = |folder: &str, file: &str| {
        let folder = format!("{}/{folder}", lab.path("tarefa"));
        std::fs::create_dir_all(&folder).unwrap();
        std::fs::write(format!("{folder}/{file}"), "x\n").unwrap();
    };
    // Cópia do que já era seu, e o estado de uma ferramenta.
    lab.write("tarefa", "anotacoes.txt", "suas\n");
    inside(".ferramenta/estado", "sessao.json");
    assert_eq!(midway(), Err(Undelivered::Empty));

    lab.write("tarefa", "novo.rs", "criado agora\n");
    assert!(matches!(midway(), Err(Undelivered::Loose(_))));
    lab.commit("tarefa", "novo.rs", "criado agora\n");
    assert!(matches!(midway(), Ok(Settled::Clean(_))));
    inside(".github/workflows", "ci.yml");
    assert!(matches!(midway(), Err(Undelivered::Loose(_))));
    // Entregue por ela, quem confere isso é a revisora.
    assert!(matches!(
        settle(&lab.git, &site, None, false),
        Ok(Settled::Clean(_))
    ));
}

/// D36: direto na pasta do projeto conta o que mudou desde o pedido, e não o
/// que você já tinha deixado pela metade.
#[test]
fn na_pasta_do_projeto_conta_o_que_mudou_desde_o_pedido() {
    let lab = Lab::new();
    lab.write("app", "a.rs", "seu, pela metade\n");
    lab.write("app", "solto.txt", "seu\n");
    let path = lab.path("app");
    let place = Place {
        root: path.clone(),
        path: path.clone(),
        base: "main".into(),
        remote: false,
        since: since(&lab.git, &path),
    };
    assert!(place.in_place());
    let site = Site {
        workbench: "w".into(),
        branch: "main".into(),
        base: "main".into(),
        places: vec![place],
        cast: Cast::default(),
    };
    let before = inspect(&lab.git, &site, false).unwrap();
    assert_eq!((before.files, before.touches_code), (0, false));
    lab.write("app", "b.rs", "da bancada\n");
    let after = inspect(&lab.git, &site, false).unwrap();
    assert_eq!((after.files, after.touches_code), (1, true));
    assert_ne!(before.commit, after.commit);
    // Olhar não mexe em nada seu.
    assert_eq!(lab.read("app", "a.rs").unwrap(), "seu, pela metade\n");
}

/// D38: ele conta o que há na pasta sem ler código.
#[test]
fn a_pasta_em_poucas_linhas() {
    let lab = Lab::served();
    let site = lab.task("origin/main");
    lab.commit("tarefa", "b.rs", "um\n");
    lab.write("tarefa", "c.rs", "solto\n");
    let text = glance(&lab.git, &site.places);
    for part in [
        "branch duo/chat",
        "1 commit ainda não está na origin/main",
        "Fora de commit, 1 arquivo(s): c.rs",
        "muda b.rs",
    ] {
        assert!(text.contains(part), "faltou {part:?} em:\n{text}");
    }
    let nowhere = Place {
        path: lab.path("nada"),
        ..site.places[0].clone()
    };
    assert_eq!(glance(&lab.git, &[nowhere]), "A pasta dela não tem git.");
}

/// D43: a bancada só sai se nada dela se perde, e a branch vai junto.
#[test]
fn a_bancada_so_sai_com_tudo_na_principal() {
    let lab = Lab::new();
    lab.write("app", "anotacoes.txt", "suas\n");
    let site = lab.task("main");
    lab.write("tarefa", "anotacoes.txt", "suas\n");
    lab.commit("tarefa", "a.rs", "dois\n");
    let dir = lab.path("tarefa");
    lab.go(&dir, &["rm", "-q", "--cached", "anotacoes.txt"]);
    lab.go(&dir, &["commit", "-q", "--amend", "--no-edit"]);
    let left = || clearable(&lab.git, &site).map_err(|why| why.clone());
    assert_eq!(left(), Err("há commit nela que não está na main".into()));

    let app = lab.path("app");
    lab.go(&app, &["merge", "-q", "--ff-only", "duo/chat"]);
    assert_eq!(left(), Ok(()));
    // O que uma ferramenta guarda muda dos dois lados, e não segura ninguém.
    for (folder, text) in [(&app, "velho"), (&dir, "novo")] {
        std::fs::create_dir_all(format!("{folder}/.ferramenta")).unwrap();
        std::fs::write(format!("{folder}/.ferramenta/estado.json"), text).unwrap();
    }
    assert_eq!(left(), Ok(()));
    lab.write("tarefa", "notas.txt", "só aqui\n");
    let why = left().unwrap_err();
    assert_eq!(why, "1 arquivo dela não está na main: notas.txt");
    std::fs::remove_file(format!("{dir}/notas.txt")).unwrap();
    lab.write("tarefa", "a.rs", "três\n");
    assert!(left().unwrap_err().contains("a.rs"));
    lab.go(&dir, &["checkout", "-q", "--", "a.rs"]);

    lab.go(&app, &["worktree", "remove", "--force", &dir]);
    assert_eq!(left(), Ok(()), "a pasta já saiu");
    drop_branch(&lab.git, &site);
    assert_eq!(lab.go(&app, &["branch", "--list", "duo/chat"]).trim(), "");
}

/// D43: com commit que não entrou, a branch fica.
#[test]
fn a_branch_com_commit_so_dela_nao_se_apaga() {
    let lab = Lab::new();
    let site = lab.task("main");
    lab.commit("tarefa", "a.rs", "dois\n");
    let app = lab.path("app");
    lab.go(
        &app,
        &["worktree", "remove", "--force", &lab.path("tarefa")],
    );
    drop_branch(&lab.git, &site);
    assert_ne!(lab.go(&app, &["branch", "--list", "duo/chat"]).trim(), "");
}

/// D50: a que não vai para a principal não espera o que entrou nela nem precisa
/// de commit; e o git diz se ela mudou o que o projeto já tinha.
#[test]
fn a_que_fica_fora_da_principal_entrega_sem_estar_em_dia() {
    let lab = Lab::new();
    let site = lab.task("main");
    let seen = |apart: bool| inspect(&lab.git, &site, apart);
    let empty = seen(true).unwrap();
    assert_eq!((empty.files, empty.alters), (0, false));
    std::fs::create_dir_all(lab.path("tarefa/docs")).unwrap();
    lab.commit("tarefa", "docs/prototipo.html", "<p>\n");
    lab.commit("tarefa", "rascunho.rs", "novo\n");
    lab.commit("app", "b.rs", "da principal\n");
    assert!(matches!(seen(false), Err(Undelivered::Behind { .. })));
    let new = seen(true).unwrap();
    assert_eq!(
        (new.files, new.alters),
        (2, false),
        "arquivo novo não muda o app"
    );
    lab.commit("tarefa", "docs/prototipo.html", "<b>\n");
    assert!(!seen(true).unwrap().alters);
    lab.commit("tarefa", "a.rs", "dois\n");
    assert!(seen(true).unwrap().alters);
}
