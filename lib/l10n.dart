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
  'accentCrimson': ['Crimson', 'Carmesí', 'Carmesim', '크림슨', 'クリムゾン'],
  'accentYellow': ['Yellow', 'Amarillo', 'Amarelo', '노랑', '黄色'],
  'accentGreen': ['Green', 'Verde', 'Verde', '초록', 'グリーン'],
  'accentBlue': ['Blue', 'Azul', 'Azul', '파랑', 'ブルー'],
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
  'connSound': [
    'Connection sound',
    'Sonido de conexión',
    'Som de conexão',
    '연결 사운드',
    '接続サウンド'
  ],
  'connSoundHint': [
    'A short chime when the lightstick connects.',
    'Una campanita corta cuando el lightstick se conecta.',
    'Um sininho curto quando o lightstick conecta.',
    '라이트스틱이 연결될 때 짧은 차임이 울립니다.',
    'ライトスティックが接続したときに短いチャイムが鳴ります。'
  ],
  'connectFailed': [
    'The lightstick is not responding. Remove its batteries and put them back to reset it, bring it closer, and make sure no other phone or app is connected to it.',
    'El lightstick no responde. Quítale las baterías y vuelve a ponérselas para reiniciarlo, acércalo y verifica que ningún otro teléfono o app esté conectado a él.',
    'O lightstick não responde. Tire as baterias e coloque de volta para reiniciá-lo, aproxime e confira se nenhum outro telefone ou app está conectado a ele.',
    '라이트스틱이 응답하지 않습니다. 배터리를 뺐다가 다시 넣어 재설정하고, 가까이 가져오고, 다른 휴대폰이나 앱이 연결되어 있지 않은지 확인하세요.',
    'ライトスティックが応答しません。電池を外して入れ直してリセットし、近づけて、他のスマホやアプリが接続していないか確認してください。'
  ],
  'describeProblem': [
    'Describe your problem in as much detail as possible.',
    'Describe tu problema con el mayor detalle posible.',
    'Descreva seu problema com o máximo de detalhes possível.',
    '문제를 최대한 자세히 설명해 주세요.',
    '問題をできるだけ詳しく説明してください。'
  ],
  'close': ['Close', 'Cerrar', 'Fechar', '닫기', '閉じる'],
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
  'reconnecting': [
    'Reconnecting...',
    'Reconectando...',
    'Reconectando...',
    '재연결 중...',
    '再接続中...'
  ],
  'stuckRedHint': [
    'If the lightstick is stuck on solid red and does not change when you press its button, remove the batteries and put them back in to reset it.',
    'Si el lightstick está en rojo fijo y no cambia al presionar el botón, quita las baterías y vuélvelas a poner para reiniciarlo.',
    'Se o lightstick estiver em vermelho fixo e não mudar ao apertar o botão, tire as baterias e coloque de volta para reiniciá-lo.',
    '라이트스틱이 빨간색으로 고정되어 버튼을 눌러도 바뀌지 않으면, 배터리를 뺐다가 다시 넣어 재설정하세요.',
    'ライトスティックが赤く固定されてボタンを押しても変わらない場合は、電池を外して入れ直してリセットしてください。'
  ],
  'retryConnection': [
    'Try again',
    'Reintentar',
    'Tentar de novo',
    '다시 시도',
    '再試行'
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
    'Nothing here yet. Bring your lightstick close: search is already running.',
    'Nada por aquí todavía. Acerca tu lightstick: la búsqueda ya está corriendo.',
    'Nada por aqui ainda. Aproxime seu lightstick: a busca já está rodando.',
    '아직 아무것도 없습니다. 라이트스틱을 가까이 가져오세요. 검색이 실행 중입니다.',
    'まだ何もありません。ライトスティックを近づけてください。検索は実行中です。'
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
  'flash': ['Flash', 'Destello', 'Pisca-pisca', '플래시', 'フラッシュ'],
  'party': ['Party', 'Fiesta', 'Festa', '파티', 'パーティー'],
  'rainbow': ['Rainbow', 'Arcoíris', 'Arco-íris', '무지개', '虹'],
  'therapy': ['Therapy', 'Terapia', 'Terapia', '테라피', 'セラピー'],
  'candle': ['Candle', 'Vela', 'Vela', '캔들', 'キャンドル'],
  'twoColor': ['Two Color', 'Dos colores', 'Duas cores', '두 가지 색상', '2色'],
  'white': ['White', 'Blanco', 'Branco', '흰색', '白'],
  'flashDesc': [
    'Fast, regular flashes of the chosen color.',
    'Destellos regulares y rápidos del color elegido.',
    'Piscadas regulares e rápidas da cor escolhida.',
    '선택한 색상이 규칙적이고 빠르게 깜빡입니다.',
    '選んだ色が規則的に速く点滅します。'
  ],
  'breathingDesc': [
    'Pulses the chosen color, like breathing.',
    'Pulsa el color elegido, como respiración.',
    'Pulsa a cor escolhida, como respiração.',
    '선택한 색상이 호흡처럼 맥동합니다.',
    '選んだ色が呼吸のように脈動します。'
  ],
  'partyDesc': [
    'Jumps fast between the 4 colors.',
    'Salta rápido entre los 4 colores.',
    'Salta rápido entre as 4 cores.',
    '4가지 색상을 빠르게 오갑니다.',
    '4色を速く切り替えます。'
  ],
  'rainbowDesc': [
    'Cycles through the 4 colors in order, slowly.',
    'Recorre los 4 colores en orden, lento.',
    'Percorre as 4 cores em ordem, devagar.',
    '4가지 색상을 순서대로 천천히 순환합니다.',
    '4色を順番にゆっくり巡ります。'
  ],
  'rotationsDesc': [
    'Spins through the 4 colors, faster than Rainbow.',
    'Gira por los 4 colores, más rápido que Arcoíris.',
    'Gira pelas 4 cores, mais rápido que Arco-íris.',
    '무지개보다 빠르게 4가지 색상을 회전합니다.',
    '虹より速く4色を回転します。'
  ],
  'gradientDesc': [
    'Sequence of up to 4 colors you choose, in order.',
    'Secuencia de hasta 4 colores que tú eliges, en orden.',
    'Sequência de até 4 cores que você escolhe, em ordem.',
    '직접 고른 최대 4가지 색상의 순서입니다.',
    '選んだ最大4色のシーケンスです。'
  ],
  'therapyDesc': [
    'Changes slowly between colors, to relax.',
    'Cambia lento entre los colores, para relajarse.',
    'Muda devagar entre as cores, para relaxar.',
    '휴식을 위해 색상이 천천히 바뀝니다.',
    'リラックスできるよう色がゆっくり変わります。'
  ],
  'candleDesc': [
    'Orange lit for long stretches with short irregular blackouts.',
    'Naranja encendido largo con apagones cortos e irregulares.',
    'Laranja aceso por longos períodos com apagões curtos e irregulares.',
    '주황색이 길게 켜지고 짧고 불규칙하게 꺼집니다.',
    'オレンジが長く灯り、短く不規則に消えます。'
  ],
  'twoColorDesc': [
    'Alternates between exactly two colors.',
    'Alterna entre exactamente dos colores, ida y vuelta.',
    'Alterna entre exatamente duas cores.',
    '정확히 두 가지 색상을 번갈아 표시합니다.',
    'ちょうど2色を交互に表示します。'
  ],
  'musicDesc': [
    'Reacts to the rhythm with the microphone.',
    'Reacciona al ritmo con el micrófono.',
    'Reage ao ritmo com o microfone.',
    '마이크로 리듬에 반응합니다.',
    'マイクでリズムに反応します。'
  ],
  'sequencePick': [
    'Gradient / Sequence: up to 4 colors (tap to change, fifth tap turns the slot off)',
    'Degradado / Secuencia: hasta 4 colores (toca para cambiar, el quinto toque apaga la posición)',
    'Gradiente / Sequência: até 4 cores (toque para mudar, o quinto toque apaga a posição)',
    '그라데이션 / 시퀀스: 최대 4가지 색상 (눌러서 변경, 다섯 번째 누르면 꺼짐)',
    'グラデーション / シーケンス：最大4色（タップで変更、5回目でオフ）'
  ],
  'twoColorPick': [
    'Two Color: exactly 2 colors',
    'Dos colores: exactamente 2 colores',
    'Duas cores: exatamente 2 cores',
    '두 가지 색상: 정확히 2가지',
    '2色：ちょうど2色'
  ],
  'nativeFxHint': [
    'Experimental: sends the factory effect exactly like the official app, without disconnecting. On this model it may not load; pick a color to return to normal control.',
    'Experimental: manda el efecto de fábrica tal como la app oficial, sin desconectar. En este modelo puede no cargar; si no se ve, elige un color para volver al control normal.',
    'Experimental: envia o efeito de fábrica como o app oficial, sem desconectar. Neste modelo pode não carregar; escolha uma cor para voltar ao controle normal.',
    '실험적 기능: 공식 앱처럼 공장 효과를 보내며 연결을 끊지 않습니다. 이 모델에서는 로드되지 않을 수 있습니다. 색상을 고르면 일반 제어로 돌아갑니다.',
    '実験的機能：公式アプリと同じ工場効果を送信し、切断しません。このモデルでは読み込まれない場合があります。色を選ぶと通常制御に戻ります。'
  ],
  'nativePartyDesc': [
    'Fast colors.',
    'Colores rápidos.',
    'Cores rápidas.',
    '빠른 색상.',
    '速い色。'
  ],
  'nativeTherapyDesc': [
    'Smooth transitions.',
    'Transiciones suaves.',
    'Transições suaves.',
    '부드러운 전환.',
    '滑らかな遷移。'
  ],
  'nativeCandleDesc': [
    'Factory firmware effect.',
    'Efecto nativo del firmware.',
    'Efeito nativo do firmware.',
    '펌웨어 기본 효과.',
    'ファームウェアのネイティブ効果。'
  ],
  'nativeTwoDesc': [
    'Alternates two colors.',
    'Alterna dos colores.',
    'Alterna duas cores.',
    '두 가지 색상을 번갈아 표시합니다.',
    '2色を交互に表示します。'
  ],
  'nativeRainbowDesc': [
    'Continuous rainbow.',
    'Arcoíris continuo.',
    'Arco-íris contínuo.',
    '연속 무지개.',
    '連続した虹。'
  ],
  'musicListening': [
    'Listening... the light dances with the music',
    'Escuchando... la luz baila con la música',
    'Ouvindo... a luz dança com a música',
    '듣는 중... 빛이 음악과 함께 춤춥니다',
    'リスニング中... 光が音楽と踊ります'
  ],
  'micOff': [
    'The microphone is off',
    'El micrófono está apagado',
    'O microfone está desligado',
    '마이크가 꺼져 있습니다',
    'マイクはオフです'
  ],
  'musicHint': [
    'The microphone picks up speaker music and concert sound. Each beat changes color.',
    'El micrófono capta la música del altavoz y el sonido del concierto. Cada golpe cambia de color.',
    'O microfone capta a música do alto-falante e o som do concerto. Cada batida muda a cor.',
    '마이크가 스피커 음악과 콘서트 소리를 듣습니다. 박자마다 색상이 바뀝니다.',
    'マイクがスピーカーの音楽とコンサートの音を拾います。拍ごとに色が変わります。'
  ],
  'micPermission': [
    'Music mode needs microphone permission to hear the rhythm and move the light. Enable it in app settings.',
    'El modo música necesita permiso de micrófono para escuchar el ritmo y mover la luz. Actívalo en los ajustes de la app.',
    'O modo música precisa de permissão do microfone para ouvir o ritmo e mover a luz. Ative nas configurações do app.',
    '음악 모드는 리듬을 듣고 빛을 움직이기 위해 마이크 권한이 필요합니다. 앱 설정에서 허용하세요.',
    '音楽モードではリズムを聞いて光を動かすためにマイク権限が必要です。アプリ設定で許可してください。'
  ],
  'batteryNote': [
    'estimate by usage time, assuming ~{h} h per set of batteries (hold to edit)',
    'estimación por tiempo de uso, suponiendo ~{h} h por juego de pilas (mantén pulsado para editar)',
    'estimativa por tempo de uso, supondo ~{h} h por jogo de baterias (segure para editar)',
    '사용 시간 기준 추정치, 배터리 세트당 약 {h}시간 가정 (길게 눌러 편집)',
    '使用時間による推定、電池1セット約{h}時間想定（長押しで編集）'
  ],
  'battery': [
    'Battery (estimate)',
    'Batería (estimación)',
    'Bateria (estimativa)',
    '배터리 (추정치)',
    'バッテリー（推定）'
  ],
  'batteryUsageHours': ['h of use', 'h de uso', 'h de uso', '시간 사용', '時間使用'],
  'batteryNewBatteries': [
    'New batteries',
    'Pilas nuevas',
    'Baterias novas',
    '새 배터리',
    '新しい電池'
  ],
  'saveLsTitle': [
    'Save lightstick',
    'Guardar lightstick',
    'Salvar lightstick',
    '라이트스틱 저장',
    'ライトスティックを保存'
  ],
  'saveLsBody': [
    'Give it a name to recognize it and connect faster next time, without scanning.',
    'Ponle un nombre para reconocerlo y conectar más rápido la próxima vez, sin buscarlo en el escaneo.',
    'Dê um nome para reconhecê-lo e conectar mais rápido da próxima vez, sem escanear.',
    '이름을 붙이면 다음에 스캔 없이 더 빠르게 연결할 수 있습니다.',
    '名前を付けると、次回スキャンせずに素早く接続できます。'
  ],
  'saveLsPrefix': [
    'Lightstick of ',
    'Lightstick de ',
    'Lightstick de ',
    '라이트스틱 ',
    'ライトスティック '
  ],
  'saveLsHint': [
    'Lightstick of...',
    'Lightstick de...',
    'Lightstick de...',
    '라이트스틱...',
    'ライトスティック...'
  ],
  'notNow': ['Not now', 'Ahora no', 'Agora não', '나중에', '今はしない'],
  'savedAs': [
    'Saved as "{name}"',
    'Guardado como "{name}"',
    'Salvo como "{name}"',
    '"{name}"으로 저장됨',
    '「{name}」として保存しました'
  ],
  'forgetBody': [
    '"{name}" will stop appearing in My lightsticks. You can find it again with a normal scan.',
    '"{name}" dejará de aparecer en Mis lightsticks. Podrás encontrarlo de nuevo con el escaneo normal.',
    '"{name}" deixará de aparecer em Meus lightsticks. Você pode encontrá-lo de novo com a busca normal.',
    '"{name}"은(는) 내 라이트스틱에 더 이상 표시되지 않습니다. 일반 스캔으로 다시 찾을 수 있습니다.',
    '「{name}」はマイライトスティックに表示されなくなります。通常のスキャンで再度見つけられます。'
  ],
  'forgot': [
    'Forgot "{name}"',
    'Se olvidó "{name}"',
    'Esqueceu "{name}"',
    '"{name}"을(를) 잊었습니다',
    '「{name}」を忘れました'
  ],
  'reportSubject': [
    'NachiGlow: error report',
    'NachiGlow: reporte de error',
    'NachiGlow: relatório de erro',
    'NachiGlow: 오류 보고',
    'NachiGlow: エラーレポート'
  ],
  'reportBody': [
    'Describe the problem:\n\n\n---\nLast BLE log lines (the full log is copied to your clipboard):\n',
    'Describe el problema:\n\n\n---\nÚltimas líneas del registro BLE (el completo quedó copiado en tu portapapeles):\n',
    'Descreva o problema:\n\n\n---\nÚltimas linhas do registro BLE (o completo foi copiado para a área de transferência):\n',
    '문제를 설명해 주세요:\n\n\n---\n최근 BLE 로그 (전체 로그는 클립보드에 복사됨):\n',
    '問題を説明してください:\n\n\n---\n最近のBLEログ（全体はクリップボードにコピー済み）:\n'
  ],
  'reportCopied': [
    'Full log copied in case you need to paste it',
    'Registro completo copiado por si lo necesitas pegar',
    'Registro completo copiado caso precise colar',
    '필요하면 붙여넣을 수 있도록 전체 로그를 복사했습니다',
    '貼り付けが必要な場合に備え、全体ログをコピーしました'
  ],
  'reportMailFail': [
    'Could not open email; log copied',
    'No se pudo abrir el correo; registro copiado',
    'Não foi possível abrir o e-mail; registro copiado',
    '이메일을 열 수 없습니다. 로그를 복사했습니다',
    'メールを開けませんでした。ログをコピーしました'
  ],
  'themeApplied': [
    '{name} theme applied',
    'Tema {name} aplicado',
    'Tema {name} aplicado',
    '{name} 테마 적용됨',
    '{name}テーマを適用しました'
  ],
  'materialYouUnavailable': [
    'Material You is not available on this phone; crimson is used',
    'Material You no está disponible en este teléfono; se usa el carmesí',
    'O Material You não está disponível neste telefone; usa-se o carmesim',
    '이 전화에서는 Material You를 사용할 수 없어 크림슨을 사용합니다',
    'この端末ではMaterial Youが使えないため、クリムゾンを使用します'
  ],
  'dedicationTitle': [
    'For Steph',
    'Para Steph',
    'Para Steph',
    'Steph에게',
    'Stephへ'
  ],
  'dedicationBody': [
    'Because your light shines brightest of all. This app exists so it never stops shining.',
    'Porque tu luz es la que mejor brilla de todas. Esta app existe para que nunca deje de brillar.',
    'Porque a sua luz é a que mais brilha de todas. Este app existe para que ela nunca pare de brilhar.',
    '당신의 빛이 가장 밝게 빛나니까요. 이 앱은 그 빛이 꺼지지 않도록 존재합니다.',
    'あなたの光が一番輝いているから。このアプリは、その光が消えないためにあります。'
  ],
  'batteryLowWarning': [
    'Low estimate: put in fresh batteries, especially if it disconnects on warm colors.',
    'Estimación baja: pon pilas nuevas, sobre todo si se desconecta con colores cálidos.',
    'Estimativa baixa: coloque baterias novas, principalmente se desconectar com cores quentes.',
    '추정치가 낮습니다: 새 배터리를 넣으세요. 특히 따뜻한 색상에서 끊기면요.',
    '推定が低いです。新しい電池を入れてください。特に暖色で切れる場合。'
  ],
  'colorRed': ['Red', 'Rojo', 'Vermelho', '빨강', '赤'],
  'colorYellow': ['Yellow', 'Amarillo', 'Amarelo', '노랑', '黄色'],
  'colorGreen': ['Green', 'Verde', 'Verde', '초록', '緑'],
  'colorBlue': ['Blue', 'Azul', 'Azul', '파랑', '青'],
  'batteryUsageMinutes': [
    'min of use',
    'min de uso',
    'min de uso',
    '분 사용',
    '分使用'
  ],
  'sleepTimer': [
    'Sleep timer',
    'Temporizador de apagado',
    'Timer para desligar',
    '자동 끄기 타이머',
    'スリープタイマー'
  ],
  'sleepTimerHint': [
    'Turns the light off by itself after the chosen time.',
    'Apaga la luz sola tras el tiempo elegido.',
    'Desliga a luz sozinho após o tempo escolhido.',
    '선택한 시간이 지나면 자동으로 꺼집니다.',
    '選んだ時間が過ぎると自動で消えます。'
  ],
  'sleepOff': ['Off', 'Apagado', 'Desligado', '끔', 'オフ'],
  'minutesShort': ['{n} min', '{n} min', '{n} min', '{n}분', '{n}分'],
  'reorderHint': [
    'Hold a mode to reorder the list. Your order is saved.',
    'Mantén pulsado un modo para reordenar la lista. Tu orden se guarda.',
    'Segure um modo para reordenar a lista. Sua ordem é salva.',
    '모드를 길게 눌러 순서를 바꾸세요. 순서는 저장됩니다.',
    'モードを長押しして並べ替えます。順序は保存されます。'
  ],
  'reorderDone': ['Done', 'Listo', 'Pronto', '완료', '完了'],
  'backup': ['Backup', 'Copia de seguridad', 'Backup', '백업', 'バックアップ'],
  'backupHint': [
    'Export or import your theme, language, mode order, saved lightsticks and battery usage.',
    'Exporta o importa tu tema, idioma, orden de modos, lightsticks guardados y uso de batería.',
    'Exporte ou importe seu tema, idioma, ordem dos modos, lightsticks salvos e uso de bateria.',
    '테마, 언어, 모드 순서, 저장된 라이트스틱, 배터리 사용량을 내보내거나 가져옵니다.',
    'テーマ、言語、モード順序、保存済みライトスティック、電池使用量を書き出し／読み込みします。'
  ],
  'exportHint': [
    'Create a copy of your theme, language, mode order and saved lightsticks.',
    'Crea una copia de tu tema, idioma, orden de modos y lightsticks guardados.',
    'Crie uma cópia do seu tema, idioma, ordem dos modos e lightsticks salvos.',
    '테마, 언어, 모드 순서, 저장된 라이트스틱의 복사본을 만듭니다.',
    'テーマ、言語、モード順序、保存済みライトスティックのコピーを作成します。'
  ],
  'importHint': [
    'Import your theme, language, mode order and saved lightsticks from a previous copy.',
    'Importa tu tema, idioma, orden de modos y lightsticks guardados de una copia anterior.',
    'Importe seu tema, idioma, ordem dos modos e lightsticks salvos de uma cópia anterior.',
    '이전 복사본에서 테마, 언어, 모드 순서, 저장된 라이트스틱을 가져옵니다.',
    '以前のコピーからテーマ、言語、モード順序、保存済みライトスティックを読み込みます。'
  ],
  'sleepCustom': ['Custom', 'Personalizado', 'Personalizado', '사용자 지정', 'カスタム'],
  'sleepMinutesField': ['Minutes', 'Minutos', 'Minutos', '분', '分'],
  'sleepSecondsField': ['Seconds', 'Segundos', 'Segundos', '초', '秒'],
  'secondsShort': ['{n} s', '{n} s', '{n} s', '{n}초', '{n}秒'],
  'batteryExpectedTitle': [
    'Expected battery life (hours)',
    'Uso esperado de pilas (horas)',
    'Uso esperado das baterias (horas)',
    '예상 배터리 사용 시간(시간)',
    '電池の想定使用時間（時間）'
  ],
  'batteryExpectedHint': [
    'How many hours a fresh set of batteries lasts you. The estimate uses this number.',
    'Cuántas horas te dura un juego de pilas nuevas. La estimación usa este número.',
    'Quantas horas um jogo de baterias novas dura para você. A estimativa usa esse número.',
    '새 배터리 세트가 몇 시간 가는지 입력하세요. 추정치에 사용됩니다.',
    '新しい電池1セットが何時間持つか。推定にこの数字を使います。'
  ],
  'exportBackup': [
    'Export backup',
    'Exportar copia',
    'Exportar backup',
    '백업 내보내기',
    'バックアップを書き出す'
  ],
  'importBackup': [
    'Import backup',
    'Importar copia',
    'Importar backup',
    '백업 가져오기',
    'バックアップを読み込む'
  ],
  'backupImported': [
    'Backup imported',
    'Copia importada',
    'Backup importado',
    '백업을 가져왔습니다',
    'バックアップを読み込みました'
  ],
  'backupImportFail': [
    'That file is not a valid NachiGlow backup',
    'Ese archivo no es una copia válida de NachiGlow',
    'Esse arquivo não é um backup válido do NachiGlow',
    'NachiGlow 백업 파일이 아닙니다',
    'NachiGlowのバックアップファイルではありません'
  ],
  'help': ['Help', 'Ayuda', 'Ajuda', '도움말', 'ヘルプ'],
  'helpConnectTitle': [
    'How to connect, step by step',
    'Cómo conectar, paso a paso',
    'Como conectar, passo a passo',
    '연결 방법 단계별 안내',
    '接続方法（ステップごと）'
  ],
  'helpConnectBody': [
    '1. Put fresh batteries in the lightstick and turn it on with its button.\n2. Open NachiGlow and tap the lightstick when it appears.\n3. The lightstick lights up in one color: tap that same color on screen (color verification).\n4. Done: you enter with that color and can control it.',
    '1. Pon pilas nuevas en el lightstick y préndelo con su botón.\n2. Abre NachiGlow y toca el lightstick cuando aparezca.\n3. El lightstick prende de un color: toca ese mismo color en pantalla (verificación de color).\n4. Listo: entras con ese color y ya lo controlas.',
    '1. Coloque baterias novas no lightstick e ligue pelo botão.\n2. Abra o NachiGlow e toque no lightstick quando aparecer.\n3. O lightstick acende em uma cor: toque a mesma cor na tela (verificação de cor).\n4. Pronto: você entra com essa cor e já controla.',
    '1. 라이트스틱에 새 배터리를 넣고 버튼으로 켜세요.\n2. NachiGlow를 열고 라이트스틱이 나타나면 누르세요.\n3. 라이트스틱이 한 가지 색으로 켜집니다: 화면에서 같은 색을 누르세요(색상 확인).\n4. 완료: 그 색상으로 들어가 제어할 수 있습니다.',
    '1. ライトスティックに新しい電池を入れ、ボタンで電源を入れます。\n2. NachiGlowを開き、ライトスティックが表示されたらタップします。\n3. ライトスティックが1色に光ります。画面で同じ色をタップしてください（色の確認）。\n4. 完了。その色で入って操作できます。'
  ],
  'helpPairTitle': [
    'Do not pair it in phone Bluetooth settings',
    'No lo emparejes en los ajustes Bluetooth del teléfono',
    'Não pareie nas configurações Bluetooth do telefone',
    '휴대폰 블루투스 설정에서 페어링하지 마세요',
    '端末のBluetooth設定でペアリングしないでください'
  ],
  'helpPairBody': [
    'NachiGlow connects directly over BLE. The lightstick will not show as "connected" in your phone Bluetooth settings, and that is normal. Pairing it there can break the connection: always connect from inside the app.',
    'NachiGlow se conecta directo por BLE. El lightstick no saldrá como "conectado" en los ajustes Bluetooth de tu teléfono, y es normal. Emparejarlo ahí puede romper la conexión: conéctate siempre desde la app.',
    'O NachiGlow conecta direto por BLE. O lightstick não aparecerá como "conectado" nas configurações Bluetooth do telefone, e isso é normal. Parear lá pode quebrar a conexão: conecte sempre pelo app.',
    'NachiGlow는 BLE로 직접 연결됩니다. 휴대폰 블루투스 설정에 "연결됨"으로 표시되지 않는 것이 정상입니다. 거기서 페어링하면 연결이 깨질 수 있으니 항상 앱에서 연결하세요.',
    'NachiGlowはBLEで直接接続します。端末のBluetooth設定に「接続済み」と表示されなくても正常です。そこでペアリングすると接続が壊れることがあるので、必ずアプリから接続してください。'
  ],
  'helpBatteriesTitle': [
    'Fresh batteries matter',
    'Las pilas nuevas importan',
    'Baterias novas importam',
    '새 배터리가 중요합니다',
    '新しい電池が大事です'
  ],
  'helpBatteriesBody': [
    'With weak batteries the lightstick disconnects or locks up, especially on warm colors (red and amber-yellow) and in effects. If colors start failing, change all batteries for fresh ones of the same type before blaming the app. The battery percentage in the app is only an estimate by usage time: the lightstick always reports 100%.',
    'Con pilas débiles el lightstick se desconecta o se bloquea, sobre todo con colores cálidos (rojo y amarillo ámbar) y en efectos. Si los colores empiezan a fallar, cambia todas las pilas por nuevas del mismo tipo antes de culpar a la app. El porcentaje de batería en la app es solo una estimación por tiempo de uso: el lightstick siempre reporta 100%.',
    'Com baterias fracas o lightstick desconecta ou trava, principalmente em cores quentes (vermelho e amarelo-âmbar) e efeitos. Se as cores começarem a falhar, troque todas as baterias por novas do mesmo tipo antes de culpar o app. A porcentagem no app é só uma estimativa por tempo de uso: o lightstick sempre reporta 100%.',
    '배터리가 약하면 특히 따뜻한 색상(빨강, 호박색 노랑)과 효과에서 끊기거나 멈춥니다. 색상이 실패하기 시작하면 앱을 탓하기 전에 모든 배터리를 같은 종류의 새것으로 바꾸세요. 앱의 배터리 %는 사용 시간 기준 추정치일 뿐입니다. 라이트스틱은 항상 100%로 보고합니다.',
    '電池が弱いと、特に暖色（赤とアンバーイエロー）やエフェクトで切断・フリーズします。色がおかしくなったら、アプリのせいにする前に全部新しい同じ種類の電池に替えてください。アプリの電池％は使用時間による推定です。ライトスティックは常に100％と報告します。'
  ],
  'helpStuckTitle': [
    'Stuck on solid red?',
    '¿Bloqueado en rojo fijo?',
    'Travado no vermelho fixo?',
    '빨간색으로 멈췄나요?',
    '赤で固まったら？'
  ],
  'helpStuckBody': [
    'If the lightstick stays solid red and does not change when you press its button, remove the batteries and put them back in to reset it. It has no power button to restart it. When reconnecting, if you went back to the home screen, tap your device again; if the connecting animation is still showing, please wait.',
    'Si el lightstick se queda en rojo fijo y no cambia al presionar su botón, quita las pilas y vuélvelas a poner para reiniciarlo. No tiene botón de apagado para reiniciar. Al reconectar, si volviste a la pantalla de inicio vuelve a hacer click en tu dispositivo; si aún aparece la animación de conexión por favor espera.',
    'Se o lightstick ficar vermelho fixo e não mudar ao apertar o botão, retire as baterias e coloque de novo para reiniciar. Ele não tem botão de desligar para reiniciar. Ao reconectar, se você voltou à tela inicial, toque no seu dispositivo de novo; se a animação de conexão ainda aparece, por favor espere.',
    '라이트스틱이 빨간색으로 고정되고 버튼을 눌러도 바뀌지 않으면 배터리를 빼고 다시 넣어 재시작하세요. 재시작 전원 버튼이 없습니다. 재연결할 때 홈 화면으로 돌아갔다면 기기를 다시 누르세요. 연결 애니메이션이 아직 보이면 기다려 주세요.',
    'ライトスティックが赤で固まり、ボタンを押しても変わらない場合は、電池を抜いて入れ直してリセットしてください。再起動用の電源ボタンはありません。再接続の際、ホーム画面に戻っていたらデバイスをもう一度タップしてください。接続アニメーションがまだ表示されている場合はお待ちください。'
  ],
  'helpColorsTitle': [
    'Only 4 real colors',
    'Solo hay 4 colores reales',
    'Só existem 4 cores reais',
    '실제 색상은 4가지뿐',
    '実際の色は4色だけ'
  ],
  'helpColorsBody': [
    'Connected over normal Bluetooth, this lightstick only produces 4 real colors: red, yellow, green and blue.',
    'Conectado por Bluetooth normal, este lightstick solo produce 4 colores reales: rojo, amarillo, verde y azul.',
    'Conectado por Bluetooth normal, este lightstick só produz 4 cores reais: vermelho, amarelo, verde e azul.',
    '일반 블루투스 연결에서는 실제 색상이 빨강, 노랑, 초록, 파랑 4가지뿐입니다.',
    '通常のBluetooth接続では、実際の色は赤、黄、緑、青の4色だけです。'
  ],
  'helpErrorsTitle': [
    'Common errors',
    'Errores comunes',
    'Erros comuns',
    '자주 발생하는 오류',
    'よくあるエラー'
  ],
  'helpErrorsBody': [
    'It does not appear when scanning: check it is on, close to the phone, and not connected to another app.\nIt disconnects on red or in effects: almost always weak batteries.\nReconnecting forever: if it is stuck solid red, remove and reinsert the batteries.\nWrong verification color tapped: reconnect and tap the color it actually lights.',
    'No aparece al buscar: revisa que esté prendido, cerca del teléfono y no conectado a otra app.\nSe desconecta con rojo o en efectos: casi siempre son pilas débiles.\nReconectando sin fin: si está en rojo fijo, quita y vuelve a poner las pilas.\nTocaste el color de verificación equivocado: reconecta y toca el color que realmente prende.',
    'Não aparece na busca: veja se está ligado, perto do telefone e não conectado a outro app.\nDesconecta no vermelho ou em efeitos: quase sempre baterias fracas.\nReconectando sem fim: se estiver vermelho fixo, retire e recoloque as baterias.\nTocou a cor de verificação errada: reconecte e toque a cor que realmente acende.',
    '스캔에 나타나지 않음: 켜져 있는지, 휴대폰 가까이 있는지, 다른 앱에 연결되지 않았는지 확인하세요.\n빨강이나 효과에서 끊김: 거의 항상 배터리 부족입니다.\n재연결이 끝나지 않음: 빨간색으로 고정됐다면 배터리를 빼고 다시 넣으세요.\n확인 색상을 잘못 눌렀음: 다시 연결해 실제로 켜지는 색을 누르세요.',
    'スキャンに出てこない：電源、距離、他のアプリに接続されていないか確認してください。\n赤やエフェクトで切れる：ほぼ電池不足です。\n再接続が終わらない：赤で固まっていたら電池を抜いて入れ直してください。\n確認の色を間違えた：再接続して実際に光る色をタップしてください。'
  ],
};
