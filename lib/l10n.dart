/// Idiomas de la interfaz. Por defecto inglés; al cambiarlo
/// en Configuraciones se guarda y queda fijo (persistido).
enum AppLanguage {
  en('🇺🇸', 'English'),
  es('🇪🇸', 'Español'),
  pt('🇧🇷', 'Português'),
  ko('🇰🇷', '한국어'),
  ja('🇯🇵', '日本語');

  const AppLanguage(this.flag, this.nativeName);
  final String flag;
  final String nativeName;
}

/// Idioma activo; AppSettings lo actualiza al cargar y al
/// cambiarlo, y la UI se repinta en vivo sin reiniciar.
AppLanguage currentLanguage = AppLanguage.en;

/// Traduce [key] al idioma activo. Orden de cada lista:
/// en, es, pt, ko, ja. Si falta la clave, regresa la clave.
String tr(String key) {
  final values = _strings[key];
  if (values == null) return key;
  return values[currentLanguage.index];
}

const Map<String, List<String>> _strings = {
  'settings': ['Settings', 'Configuraciones', 'Configurações', '설정', '設定'],
  'language': ['Language', 'Idioma', 'Idioma', '언어', '言語'],
  'languageHint': [
    'Saved automatically. The app keeps this language.',
    'Se guarda automáticamente. La app conserva este idioma.',
    'Salvo automaticamente. O app mantém este idioma.',
    '자동으로 저장됩니다. 앱은 이 언어를 유지합니다.',
    '自動で保存されます。アプリはこの言語を維持します。'
  ],
  'theme': ['App theme', 'Tema de la app', 'Tema do app', '앱 테마', 'アプリのテーマ'],
  'themeHint': [
    'Applies instantly, no restart. Material You uses your phone colors; crimson is the Nachimbong tone.',
    'El tema se aplica al instante, sin reiniciar. Material You usa los colores de tu teléfono; el carmesí es el tono del Nachimbong.',
    'Aplica na hora, sem reiniciar. Material You usa as cores do seu telefone; o carmesim é o tom do Nachimbong.',
    '즉시 적용됩니다. Material You는 휴대폰 색상을, 크림슨은 나침봉 색상을 사용합니다.',
    'すぐに適用されます。Material Youは端末の色、クリムゾンはナチンボンの色です。'
  ],
  'errorsDiag': [
    'Errors and diagnostics',
    'Errores y diagnóstico',
    'Erros e diagnóstico',
    '오류 및 진단',
    'エラーと診断'
  ],
  'sendReport': [
    'Send report by email',
    'Enviar reporte por correo',
    'Enviar relatório por e-mail',
    '이메일로 보고서 보내기',
    'メールでレポートを送信'
  ],
  'copyLog': [
    'Copy BLE log',
    'Copiar registro BLE',
    'Copiar registro BLE',
    'BLE 로그 복사',
    'BLEログをコピー'
  ],
  'logCopied': [
    'BLE log copied',
    'Registro BLE copiado',
    'Registro BLE copiado',
    'BLE 로그가 복사되었습니다',
    'BLEログをコピーしました'
  ],
  'seatDiag': [
    'Seat diagnostic',
    'Diagnóstico de asiento',
    'Diagnóstico de assento',
    '좌석 진단',
    '座席診断'
  ],
  'shareData': [
    'Share usage and diagnostic data',
    'Compartir datos de uso y diagnóstico',
    'Compartilhar dados de uso e diagnóstico',
    '사용 및 진단 데이터 공유',
    '使用状況と診断データを共有'
  ],
  'about': ['About', 'Acerca de', 'Sobre', '정보', '概要'],
  'aboutText': [
    'Bluetooth control for the Nachimbong V1. Open project, no official affiliation.',
    'Control por Bluetooth para el Nachimbong V1. Proyecto abierto, sin afiliación oficial.',
    'Controle Bluetooth para o Nachimbong V1. Projeto aberto, sem afiliação oficial.',
    '나침봉 V1용 블루투스 컨트롤. 오픈 프로젝트이며 공식 제휴는 없습니다.',
    'Nachimbong V1用Bluetoothコントロール。オープンプロジェクトで公式提携はありません。'
  ],
  'searching': [
    'Searching...',
    'Buscando...',
    'Buscando...',
    '검색 중...',
    '検索中...'
  ],
  'connecting': [
    'Connecting...',
    'Conectando...',
    'Conectando...',
    '연결 중...',
    '接続中...'
  ],
  'pairing': [
    'Pairing with your Nachimbong...',
    'Emparejando con tu Nachimbong...',
    'Emparelhando com seu Nachimbong...',
    '나침봉과 페어링 중...',
    'Nachimbongとペアリング中...'
  ],
  'verifyQ': [
    'What color did it light up? Tap that color',
    '¿De qué color prendió? Toca ese color',
    'Que cor acendeu? Toque nessa cor',
    '어떤 색으로 켜졌나요? 그 색을 누르세요',
    '何色に光りましたか？その色をタップ'
  ],
  'myLightsticks': [
    'MY LIGHTSTICKS',
    'MIS LIGHTSTICKS',
    'MEUS LIGHTSTICKS',
    '내 라이트스틱',
    'マイライトスティック'
  ],
  'found': [
    'FOUND DEVICES',
    'DISPOSITIVOS ENCONTRADOS',
    'DISPOSITIVOS ENCONTRADOS',
    '발견된 기기',
    '見つかったデバイス'
  ],
  'nothingYet': [
    'Nothing here yet. Turn on your lightstick and bring it close: search is already running.',
    'Nada por aquí todavía. Prende tu lightstick y acércalo: la búsqueda ya está corriendo.',
    'Nada por aqui ainda. Ligue seu lightstick e aproxime: a busca já está rodando.',
    '아직 아무것도 없습니다. 라이트스틱을 켜고 가까이 가져오세요. 검색이 실행 중입니다.',
    'まだ何もありません。ライトスティックを点けて近づけてください。検索は実行中です。'
  ],
  'showLog': [
    'View BLE log',
    'Ver registro BLE',
    'Ver registro BLE',
    'BLE 로그 보기',
    'BLEログを表示'
  ],
  'hideLog': [
    'Hide log',
    'Ocultar registro',
    'Ocultar registro',
    '로그 숨기기',
    'ログを隠す'
  ],
  'btPerms': [
    'Grant Bluetooth permissions',
    'Dar permisos de Bluetooth',
    'Conceder permissões de Bluetooth',
    '블루투스 권한 허용',
    'Bluetooth権限を許可'
  ],
  'comingSoon': [
    'V2 support coming soon...',
    'El soporte para la V2 llegará pronto...',
    'Suporte à V2 em breve...',
    'V2 지원이 곧 제공됩니다...',
    'V2サポートは近日公開...'
  ],
  'soon': [
    'Coming soon...',
    'Próximamente...',
    'Em breve...',
    '곧 출시...',
    '近日公開...'
  ],
  'rename': ['Rename', 'Renombrar', 'Renomear', '이름 변경', '名前を変更'],
  'renameLs': [
    'Rename lightstick',
    'Renombrar lightstick',
    'Renomear lightstick',
    '라이트스틱 이름 변경',
    'ライトスティックの名前を変更'
  ],
  'name': ['Name', 'Nombre', 'Nome', '이름', '名前'],
  'cancel': ['Cancel', 'Cancelar', 'Cancelar', '취소', 'キャンセル'],
  'save': ['Save', 'Guardar', 'Salvar', '저장', '保存'],
  'forget': ['Forget', 'Olvidar', 'Esquecer', '잊기', '忘れる'],
  'forgetLs': [
    'Forget lightstick',
    'Olvidar lightstick',
    'Esquecer lightstick',
    '라이트스틱 잊기',
    'ライトスティックを忘れる'
  ],
  'saved': ['Saved', 'Guardado', 'Salvo', '저장됨', '保存済み'],
  'forceVerify': [
    'Force color verification',
    'Forzar verificación de color',
    'Forçar verificação de cor',
    '색상 확인 강제 실행',
    '色の確認を強制'
  ],
  'color': ['Color', 'Color', 'Cor', '색상', '色'],
  'colorsAvail': [
    'Available lightstick colors: on this model only red, orange, green and blue light up.',
    'Colores disponibles del lightstick: en este modelo solo prenden rojo, naranja, verde y azul.',
    'Cores disponíveis: neste modelo só acendem vermelho, laranja, verde e azul.',
    '사용 가능한 색상: 이 모델은 빨강, 주황, 초록, 파랑만 켜집니다.',
    '使用できる色：このモデルは赤・オレンジ・緑・青のみ点灯します。'
  ],
  'on': ['On', 'Encendido', 'Ligado', '켜짐', 'オン'],
  'off': ['Off', 'Apagado', 'Desligado', '꺼짐', 'オフ'],
  'fixed': ['Fixed', 'Fijo', 'Fixo', '고정', '固定'],
  'breathing': ['Breathing', 'Respiración', 'Respiração', '호흡', '呼吸'],
  'rotations': ['Rotations', 'Rotaciones', 'Rotações', '회전', 'ローテーション'],
  'gradient': ['Gradient', 'Degradado', 'Gradiente', '그라데이션', 'グラデーション'],
  'music': ['Music', 'Música', 'Música', '음악', '音楽'],
  'speed': ['Speed', 'Velocidad', 'Velocidade', '속도', '速度'],
  'stopShow': ['Stop show', 'Parar show', 'Parar show', '쇼 중지', 'ショーを停止'],
  'nativeFx': [
    'Native lightstick effects',
    'Efectos nativos del lightstick',
    'Efeitos nativos do lightstick',
    '라이트스틱 기본 효과',
    'ライトスティックのネイティブ効果'
  ],
  'disconnect': ['Disconnect', 'Desconectar', 'Desconectar', '연결 해제', '切断'],
  'duoMode': ['duo mode', 'modo dúo', 'modo duo', '듀오 모드', 'デュオモード'],
  'swipeTap': [
    'Swipe or tap',
    'Desliza o toca',
    'Deslize ou toque',
    '밀거나 누르세요',
    'スワイプまたはタップ'
  ],
  'noMessages': [
    'No messages yet.',
    'Sin mensajes todavía.',
    'Sem mensagens ainda.',
    '아직 메시지가 없습니다.',
    'まだメッセージはありません。'
  ],
  'deleteLog': [
    'Delete log',
    'Borrar registro',
    'Apagar registro',
    '로그 삭제',
    'ログを削除'
  ],
  'statusSearching': [
    'Searching for your lightstick',
    'Buscando tu lightstick',
    'Buscando seu lightstick',
    '라이트스틱 검색 중',
    'ライトスティックを検索中'
  ],
  'statusConnecting': ['Connecting', 'Conectando', 'Conectando', '연결 중', '接続中'],
  'statusPairing': [
    'Pairing',
    'Emparejando',
    'Emparelhando',
    '페어링 중',
    'ペアリング中'
  ],
  'statusVerifying': [
    'Verifying color',
    'Verificando color',
    'Verificando cor',
    '색상 확인 중',
    '色を確認中'
  ],
  'statusConnected': ['Connected', 'Conectado', 'Conectado', '연결됨', '接続済み'],
  'statusError': [
    'Something went wrong',
    'Algo salió mal',
    'Algo deu errado',
    '문제가 발생했습니다',
    '問題が発生しました'
  ],
  'statusReady': [
    'Ready to connect',
    'Listo para conectar',
    'Pronto para conectar',
    '연결 준비 완료',
    '接続準備完了'
  ],
  'modes': ['Modes', 'Modos', 'Modos', '모드', 'モード'],
  'battery': [
    'Battery (beta)',
    'Batería (beta)',
    'Bateria (beta)',
    '배터리 (베타)',
    'バッテリー（ベータ）'
  ],
};
