import 'dart:ui';

/// As cores dos objetos de cena do Duo. São da ilustração, como as do rosto:
/// não mudam com o tema nem com o estado.
abstract final class EgeonDuoArt {
  static const ink = 0x2A2530;
  static const eye = 0x15131A;
  static const white = 0xFBF6EA;

  static const wood = 0x9A6A43;
  static const woodLight = 0xBD8A5B;
  static const woodDark = 0x74492F;
  static const woodDeep = 0x523425;

  static const paper = 0xF1E4C6;
  static const paperDark = 0xD6C298;
  static const paperDeep = 0xAA9168;

  static const gold = 0xDFA940;
  static const goldLight = 0xF9DB86;
  static const goldDark = 0xA8762B;

  static const red = 0xC64B4C;
  static const redLight = 0xE98579;
  static const redDark = 0x8F303A;

  static const blue = 0x4F82C2;
  static const blueLight = 0x93BEE8;
  static const blueDark = 0x355B8E;

  static const green = 0x5F9C59;
  static const greenLight = 0x9ACB80;
  static const greenDark = 0x3F6E43;

  static const purple = 0x8B6DC2;
  static const purpleLight = 0xBFA8E8;
  static const purpleDark = 0x5C4590;

  static const pink = 0xE79AAB;
  static const pinkLight = 0xF8CBD3;

  static const steel = 0x8893A8;
  static const steelLight = 0xC5CEDA;
  static const steelDark = 0x596279;

  static const ember = 0xE9853B;
  static const emberLight = 0xFFD47C;

  static const smoke = 0xD8D4E0;
  static const smokeDark = 0xA5A1B3;
  static const soot = 0x3A3540;

  static const glass = 0xC4E6EC;
  static const night = 0x2B2454;
  static const nightLight = 0x4C3F8A;

  /// O branco puro, só para clarear outra cor na mistura.
  static const bright = 0xFFFFFF;
  static const inkLight = 0x6A6278;
  static const skin = 0xF0C8A0;

  static const plank = 0xD6A877;
  static const rope = 0xD6AE7C;
  static const cork = 0xC79A63;
  static const corkDark = 0xAD7F4B;
  static const corkLight = 0xDDB57E;
  static const card = 0xD9B777;

  static const brew = 0xA9622F;
  static const brewLight = 0xD08A50;
  static const cookie = 0xCF9550;
  static const cookieLight = 0xE0AE6C;
  static const crumb = 0x8A5A32;
  static const cake = 0xE9C48F;
  static const cakeLight = 0xF3DDB4;
  static const dough = 0xD79A55;
  static const chocolate = 0x7A4A35;
  static const toast = 0xC98A4B;
  static const toastDark = 0xBE8045;

  static const mint = 0xD6EBCB;
  static const rose = 0xF3CFC8;

  static const fur = 0x4A4658;
  static const furLight = 0x6C6780;
  static const plume = 0x8C6A52;
  static const shell = 0xEFE8DC;
  static const shellSpot = 0xBAD0E8;

  static const ash = 0x98939C;
  static const ashLight = 0xB7B2BA;
  static const ashDark = 0x837E88;
  static const ashDeep = 0x6F6A73;
  static const cinder = 0x5B5660;

  static const ice = 0xBFE4F5;
  static const iceDark = 0x7FB4D6;
  static const cold = 0x9CCBE6;
  static const frost = 0xD6EEF8;
  static const snow = 0xDCE8F2;
  static const snowDark = 0xB9CDDD;

  static const stone = 0x9A98A0;
  static const stoneDark = 0x8E8C93;
  static const moss = 0x7FA05F;
  static const clay = 0x8A6440;
  static const clayDark = 0x5D4028;
  static const dust = 0xBFA07A;
  static const soil = 0x4A3226;
  static const soilLight = 0x6B4A35;

  static const deep = 0x14264A;
  static const moonDark = 0x4A4378;
  static const laser = 0xFF3B30;
  static const laserLight = 0xFF5A4C;

  /// As letras dos desenhos pequenos.
  static const letters = <String, int>{
    'k': ink, 'w': white, //
    'b': wood, 'B': woodLight, 'd': woodDark, 'D': woodDeep,
    'p': paper, 'P': paperDark, 'q': paperDeep,
    'y': gold, 'Y': goldLight, 'x': goldDark,
    'r': red, 'R': redLight, 'e': redDark,
    'u': blue, 'U': blueLight, 'v': blueDark,
    'g': green, 'G': greenLight, 'h': greenDark,
    'm': purple, 'M': purpleLight, 'n': purpleDark,
    'i': pink, 'I': pinkLight,
    's': steel, 'S': steelLight, 't': steelDark,
    'o': ember, 'O': emberLight,
    'a': smokeDark, 'A': smoke, 'z': soot,
    'c': glass, 'l': night, 'L': nightLight,
  };

  /// A cor de cada rosto: o disco atrás dele, o aro e o nome do Duo.
  static const faceColors = <String, Color>{
    'dragao': Color(0xFF5FB3AD),
    'hidra': Color(0xFF8FB573),
    'unicornio': Color(0xFFB59ADD),
    'kitsune': Color(0xFFDC7F78),
    'grifo': Color(0xFFC79A5F),
    'kraken': Color(0xFF6D9FD8),
    'fenix': Color(0xFFE59A4E),
    'pegaso': Color(0xFF8FBFE6),
    'cerbero': Color(0xFF8A93AB),
    'minotauro': Color(0xFFB07F63),
    'coruja-lunar': Color(0xFFA493D8),
    'esfinge': Color(0xFFD9BD80),
    'yeti': Color(0xFFC3CAD2),
    'gargula': Color(0xFF9A9FA8),
    'cocatriz': Color(0xFF79B98A),
    'jackalope': Color(0xFFE0A0AD),
    'caranguejo': Color(0xFFE07A4F),
    'slime': Color(0xFFE59A4E),
    'agua-viva': Color(0xFF6CC4C8),
    'nuvem-maga': Color(0xFFB59ADD),
    'besouro': Color(0xFFD9A441),
    'cogumelo': Color(0xFF7DBA9F),
    'fantasminha': Color(0xFFE6A9B8),
    'dragaozinho': Color(0xFF86B7E6),
  };
}
