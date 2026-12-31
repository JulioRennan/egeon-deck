/// Os objetos pequenos de cena, uma letra por quadrado (ver
/// `PixelCanvas.art`).
enum Thing {
  cloudling([
    '....AAAA...', '..AAAAAAAA.', '.AAAAAAAAAA', '.AAkAAAkAAA', //
    '.AAkAAAkAAA', '.aAAAAAAAAa', '..aaaaaaaa.', '....yy.....',
    '...yyy.....', '....y......',
  ]),
  starling([
    '.....y.....', '....yyy....', '....yyy....', 'yyyyyyyyyyy', //
    '.yyykykyyy.', '..yykykyy..', '..yyyyyyy..', '.yyyy.yyyy.',
    '.yy.....yy.',
  ]),
  bunny([
    '.ww..ww.', '.wM..Mw.', '.ww..ww.', '.wwwwww.', 'wwwwwwww', //
    'wwkwwkww', 'wMwkkwMw', 'wwwwwwww', '.wwwwww.',
  ]),
  bird([
    '..BBB...', '.BBBBB..', '.BkBBBo.', '.BBBBBoo', 'BBBwwB..', //
    'SBBwwB..', '.SBBB...', '..o.o...',
  ]),
  birdUp([
    'S.BBB...', 'SSBBBB..', '.BkBBBo.', '.BBBBBoo', '..BwwB..', //
    '..BwwB..', '..BBB...', '.o...o..',
  ]),
  fish(['...ooo..o', '.oooooooo', 'okoowoooo', '.ooooooo.', '...oo...o']),
  cookie(['.GGGG.', 'GbGGGG', 'GGGbGG', 'GGGGGG', 'GbGGbG', '.GGGG.']),
  slimelet(['..oooo..', '.oyoooo.', 'ookookoo', 'ookookoo', 'oooooooo']),
  candle(['..b..', '.www.', '.www.', '.wwA.', '.wwA.', 'GGGGG']),
  candleLit([
    '..o..', '.oyo.', '.oyo.', '..y..', '.www.', '.www.', '.wwA.', //
    '.wwA.', 'GGGGG',
  ]),
  book(['rrrrrrr', 'rGGGGGr', 'rrrrrrr', 'rrrrrrr', 'ppppppp', 'rrrrrrr']),
  dragon([
    '..rr.......', '.rrrr..yy..', 'okrrr.yyyy.', 'rrrrrryyyr.', //
    '..rrrrrrrrr', '...yyyrr..r', '...r..r....',
  ]),
  dragonDown([
    '..rr.......', '.rrrr......', 'okrrr......', 'rrrrrrrrrr.', //
    '..rrryyyrrr', '...yyyyy..r', '...r.yy....',
  ]),
  key(['GG.....', 'G.GGGGG', 'GG..G.G']),
  rose(['.rr.', 'rrrr', '.rr.', '.l..', 'Ll..', '.lL.']),
  heart(['.rr.rr.', 'rMrrrrr', 'rrrrrrr', '.rrrrr.', '..rrr..', '...r...']),
  note(['.VVVV', '.V..V', '.V..V', 'VV.VV', 'VV.VV']),
  badNote(['r...r', '.r.r.', '..r..', '.r.r.', 'r...r']),
  check(['......L', '.....LL', 'L...LL.', 'LL.LL..', '.LLL...', '..L....']),
  toadlet(['.lllll.', 'llwlllw', 'lllllwl', '.ppppp.', '.pkpkp.', '.ppppp.']),
  castle1(['PpPpPpPp', 'pppppppp', 'pppppppp']),
  castle2([
    'Pp.Pp.Pp', 'pppppppp', 'pppkkppp', 'pppkkppp', 'pppkkppp', //
  ]),
  castle3([
    '...rr...', '...rrr..', '...b....', '..PpPp..', '..pppp..', //
    'P.pkkp.P', 'pppppppp', 'pppkkppp', 'pppkkppp', 'pppkkppp',
  ]),
  gem(['.ccccc.', 'cwwcccc', 'cwccccc', '.ccccc.', '..ccc..', '...c...']),
  rubyGem(['rrrrrr', 'rMMrrr', 'rMrrrr', 'rrrrrr', 'rrrrrr', '.rrrr.']),
  violetGem(['..vv..', '.vVvv.', 'vVvvvv', 'vVvvvv', '.vvvv.', '..vv..']),
  polaroidBlank([
    'wwwwwwwwww', 'wkkkkkkkkw', 'wkkkkkkkkw', 'wkkkkkkkkw', //
    'wkkkkkkkkw', 'wkkkkkkkkw', 'wkkkkkkkkw', 'wwwwwwwwww', 'wwwwwwwwww',
  ]),
  polaroidFaint([
    'wwwwwwwwww', 'waaaaaaaaw', 'waaaaaaaaw', 'waaaaaaaaw', //
    'waaagaaaaw', 'waagggagaw', 'wggggggggw', 'wwwwwwwwww', 'wwwwwwwwww',
  ]),
  polaroid([
    'wwwwwwwwww', 'wBBBBByyBw', 'wBBBBByyBw', 'wBBwBBBBBw', //
    'wBBLBBBBBw', 'wBLLLBLBBw', 'wllllllllw', 'wwwwwwwwww', 'wwwwwwwwww',
  ]),
  gavel([
    '.bbbbb.',
    'GbbbbbG',
    'GbbbbbG',
    '.bbbbb.',
    '...b...',
    '...b...',
    '...b...',
  ]),
  paperBall(['.ppP.', 'pPppp', 'ppPpP', 'Ppppp', '.pPp.']),
  brush([
    '......bb', '.....bb.', '....bb..', '...bb...', '..gg....', '.SS.....', //
    'SSS.....', 'SS......',
  ]),
  page([
    'pppppp..',
    'pPPPppp.',
    'pppppppp',
    'pPPPPPpp',
    'pppppppp',
    '.ppppppp',
  ]),
  hat([
    'kkkkkkkkkk', '.dddddddd.', '..dddddd..', '..dddddd..', //
    '..vvvvvv..', '..dddddd..', '..dddddd..',
  ]),
  bolt(['..yyy', '.yyy.', 'yyyy.', '..yy.', '.yy..', '.y...', 'y....']),
  iceRose(['.BB.', 'BwBB', '.BB.', '.B..', 'BB..', '.BB.']),
  butterfly(['mm...mm', 'mMm.mMm', 'mMMkMMm', '.mmkmm.', '.mM.Mm.']),
  butterflyShut(['..mm...', '..mMm..', '..kMMm.', '..kmm..', '..mM...']),
  paw(['.V.V.V.', '.VVVVV.', 'VVMVMVV', 'VVVMVVV', '.VVVVV.', '.VVVVV.']),
  nest(['P.P..P.P', 'bPbbPbPb', '.bbPbbb.', '..bbbb..']),
  egg(['.BB.', 'BwBB', 'BBBB', 'BBSB', '.BB.']),
  eggCracked(['.BB.', 'BwkB', 'kBkk', 'BkSB', '.BB.']),
  chick(['.yyy.', 'ykyky', 'yyoyy', 'GyyyG', '.yyy.']),
  catRough([
    'tt...tt.', 'ttttttt.', 'TtttttT.', 'ttttttt.', '.ttttt..', //
    '.tttttt.', 'tttttttt', 'tttttttt', 'tttttttt',
  ]),
  catStone([
    't.....t.', 'tt...tt.', 'TTTTTtt.', 'TkTTkTt.', 'TTkkTTt.', //
    '.TTTtt.t', '.TTTtttt', '.TTtttt.', 'TTtTttt.',
  ]),
  catAlive([
    'o.....o.', 'oo...oo.', 'ooooooo.', 'okookoo.', 'owkkwoo.', //
    '.owwoo.o', '.owwoooo', '.owoooo.', 'wwowwoo.',
  ]),
  pawn(['..T..', '.TTt.', '.TTt.', '..t..', '.TTt.', 'TTTtt']),
  birdStone([
    '..ttt...', '.ttttt..', '.tktttT.', '.tttttTT', 'tttTTt..', //
    'attTTt..', '.attt...', '..T.T...',
  ]),
  birdHalf([
    '..ttt...', '.ttttt..', '.tktttT.', '.BBBBBTT', 'BBBwwB..', //
    'SBBwwB..', '.SBBB...', '..T.T...',
  ]),
  ingot(['..yyyyyy.', '.GyyyyyG.', 'GGGGGGGGG', 'GGGGGGGGG']),
  frog([
    '.ll..ll.',
    'lwkllwkl',
    'llllllll',
    'lkkkkkkl',
    'LLLLLLLL',
    'll....ll',
  ]),
  frogSing([
    '.ll..ll.', 'lkkllkkl', 'llllllll', 'llkkkkll', 'LLrrrrLL', //
    'll....ll',
  ]),
  snail(['.ooo...k', 'oGGGo.LL', 'oGoGo.LL', 'oGGoo.L.', 'LLLLLLL.']),
  snailShy(['.ooo.', 'oGGGo', 'oGoGo', 'oGGoo', '.LLL.']),
  sprig(['...LL', '.LLLL', 'LLlL.', '.lL..', 'l....']),
  ship([
    '....b....', '....bww..', '.wwwbwww.', '.wwwbwwww', '....b....', //
    'bbbbbbbbb', '.bGbGbGb.', '..bbbbb..',
  ]),
  whale(['...BwB...', '....B....', '.SSSSS..S', 'SkSSSSSSS', 'wwwSSSSS.']),
  rocket([
    '..r..', '.rrr.', '.www.', '.wBw.', '.wBw.', '.www.', 'rwwwr', //
    'r.d.r',
  ]),
  rocketLit([
    '..r..', '.rrr.', '.www.', '.wBw.', '.wBw.', '.www.', 'rwwwr', //
    'r.d.r', '.oyo.', '..y..',
  ]),
  bulb(['.yyy.', 'ywyyy', 'yyyyy', '.yyy.', '.ggg.', '..g..']);

  const Thing(this.rows);

  final List<String> rows;
}
