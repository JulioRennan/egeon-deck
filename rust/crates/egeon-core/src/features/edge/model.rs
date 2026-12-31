//! A aresta (quem pode acionar quem) e a ligação (o par visto como uma coisa
//! só). Porte do `EdgeConfig` e do `EdgeLink`.

use serde::{Deserialize, Serialize};

/// Uma ligação dirigida entre dois nós da mesma bancada: `from` pode acionar
/// `to`.
///
/// Sempre de mão única, e ida e volta continuam sendo DUAS: é o que faz o ciclo
/// de dois e o de três serem o mesmo mecanismo, com a autorização raciocinando
/// por sentido (ADR-012). O par é desenhado como uma linha só (ADR-028).
///
/// Já teve um limite de envios (`maxSends`, ADR-077), que saiu na decisão 145:
/// o campo que um arquivo antigo ainda traga é ignorado.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct EdgeConfig {
    pub from: String,
    pub to: String,
}

impl EdgeConfig {
    pub fn new(from: impl Into<String>, to: impl Into<String>) -> Self {
        Self {
            from: from.into(),
            to: to.into(),
        }
    }
}

/// As arestas entre dois nós, colapsadas no que a tela mostra: uma linha com
/// ponta em cada extremidade que tem sentido — `───▶`, `◀───` ou `◀───▶`.
///
/// Guarda o par em ordem de nome para ter identidade estável; quem é a origem
/// do TRAÇADO é decidido na hora de desenhar, pela posição dos cards.
#[derive(Debug, Clone)]
pub struct EdgeLink {
    pub a: String,
    pub b: String,
    /// `a` pode acionar `b`. Na tela, ponta do lado de `b`.
    pub a_to_b: bool,
    /// `b` pode acionar `a`. Na tela, ponta do lado de `a`.
    pub b_to_a: bool,
}

impl EdgeLink {
    pub fn is_bidirectional(&self) -> bool {
        self.a_to_b && self.b_to_a
    }

    /// As arestas reais, que são o que vive no `workbenches.json` e o que as
    /// guardas leem.
    pub fn edges(&self) -> Vec<EdgeConfig> {
        let mut out = Vec::new();
        if self.a_to_b {
            out.push(EdgeConfig::new(&self.a, &self.b));
        }
        if self.b_to_a {
            out.push(EdgeConfig::new(&self.b, &self.a));
        }
        out
    }

    /// Próximo estado do botão: ida → ida e volta → volta → ida.
    ///
    /// Nunca passa por "nenhum dos dois": ligação sem sentido nenhum não é uma
    /// linha, é uma linha removida, e para isso existe o X ao lado.
    pub fn cycled(&self) -> EdgeLink {
        let mut next = self.clone();
        match (self.a_to_b, self.b_to_a) {
            (true, false) => {
                next.a_to_b = true;
                next.b_to_a = true;
            }
            (true, true) => {
                next.a_to_b = false;
                next.b_to_a = true;
            }
            _ => {
                next.a_to_b = true;
                next.b_to_a = false;
            }
        }
        next
    }

    /// O par em ordem de nome.
    pub fn pair<'a>(x: &'a str, y: &'a str) -> (&'a str, &'a str) {
        if x <= y { (x, y) } else { (y, x) }
    }

    /// Colapsa as arestas de uma bancada em ligações, na ordem em que aparecem.
    pub fn collapse(edges: &[EdgeConfig]) -> Vec<EdgeLink> {
        let mut links: Vec<EdgeLink> = Vec::new();
        for edge in edges {
            let (a, b) = Self::pair(&edge.from, &edge.to);
            let forward = edge.from == a;
            match links.iter_mut().find(|l| l.a == a && l.b == b) {
                Some(link) if forward => link.a_to_b = true,
                Some(link) => link.b_to_a = true,
                None => links.push(EdgeLink {
                    a: a.to_owned(),
                    b: b.to_owned(),
                    a_to_b: forward,
                    b_to_a: !forward,
                }),
            }
        }
        links
    }
}

/// Igualdade só pelo par: é o que identifica a linha na tela. Trocar a direção
/// não faz dela outra ligação — o realce sob o cursor precisa sobreviver ao
/// clique no botão.
impl PartialEq for EdgeLink {
    fn eq(&self, other: &Self) -> bool {
        self.a == other.a && self.b == other.b
    }
}

impl Eq for EdgeLink {}

#[cfg(test)]
mod tests {
    use super::*;

    fn link(a_to_b: bool, b_to_a: bool) -> EdgeLink {
        EdgeLink {
            a: "a".into(),
            b: "b".into(),
            a_to_b,
            b_to_a,
        }
    }

    fn edge(from: &str, to: &str) -> EdgeConfig {
        EdgeConfig::new(from, to)
    }

    // O par é guardado em ordem de nome para ter identidade estável.
    #[test]
    fn par_ordena_por_nome() {
        assert_eq!(EdgeLink::pair("zeta", "alfa"), ("alfa", "zeta"));
        assert_eq!(EdgeLink::pair("alfa", "zeta"), ("alfa", "zeta"));
    }

    #[test]
    fn colapsar_junta_os_dois_sentidos_numa_ligacao() {
        let links = EdgeLink::collapse(&[edge("b", "a"), edge("a", "b")]);
        assert_eq!(links.len(), 1);
        assert!(links[0].is_bidirectional());
        assert_eq!((links[0].a.as_str(), links[0].b.as_str()), ("a", "b"));
    }

    #[test]
    fn colapsar_mantem_a_ordem_de_aparicao() {
        let links = EdgeLink::collapse(&[edge("c", "d"), edge("a", "b")]);
        assert_eq!(
            links.iter().map(|l| l.a.as_str()).collect::<Vec<_>>(),
            ["c", "a"]
        );
    }

    // O botão da linha: ida → ida e volta → volta → ida. Nunca passa por
    // "nenhum sentido" — para isso existe o X.
    #[test]
    fn ciclo_nunca_chega_a_nenhum_sentido() {
        let ida = link(true, false);
        let ida_e_volta = ida.cycled();
        assert!(ida_e_volta.a_to_b && ida_e_volta.b_to_a);
        let volta = ida_e_volta.cycled();
        assert!(!volta.a_to_b && volta.b_to_a);
        let de_novo_ida = volta.cycled();
        assert!(de_novo_ida.a_to_b && !de_novo_ida.b_to_a);
    }

    #[test]
    fn so_os_sentidos_ativos_viram_arestas() {
        let edges = link(false, true).edges();
        assert_eq!(edges, [edge("b", "a")]);
    }

    // Igualdade só pelo par: trocar a direção é a MESMA linha mudando de estado.
    #[test]
    fn igualdade_da_ligacao_ignora_a_direcao() {
        assert_eq!(link(true, false), link(false, true));
    }

    // O limite de envios saiu (decisão 145): o arquivo antigo abre, e o campo
    // some na próxima gravação.
    #[test]
    fn o_limite_de_um_arquivo_antigo_e_ignorado() {
        for old in ["2", "null", "-1", "2.5"] {
            let text = format!(r#"{{"from":"a","to":"b","maxSends":{old}}}"#);
            let read: EdgeConfig = serde_json::from_str(&text).unwrap();
            assert_eq!(read, edge("a", "b"), "{old}");
            assert_eq!(
                serde_json::to_string(&read).unwrap(),
                r#"{"from":"a","to":"b"}"#
            );
        }
        assert!(serde_json::from_str::<EdgeConfig>(r#"{"from":"a"}"#).is_err());
    }
}
