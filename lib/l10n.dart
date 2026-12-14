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
    'Concert color test (diagnostic)',
    'Prueba de colores de concierto (diagnóstico)',
    'Teste de cores de concerto (diagnóstico)',
    '콘서트 색상 테스트 (진단)',
    'コンサート色テスト（診断）'
  ],
  'seatDiagHint': [
    'Read-only check: asks if the lightstick answers concert-system commands that could unlock full RGB colors. It does not change any color; results go to the BLE log.',
    'Prueba de solo lectura: pregunta si el lightstick responde a los comandos del sistema de concierto que podrían desbloquear todos los colores RGB. No cambia ningún color; el resultado queda en el registro BLE.',
    'Teste somente leitura: pergunta se o lightstick responde aos comandos do sistema de concerto que poderiam desbloquear todas as cores RGB. Não muda nenhuma cor; o resultado fica no registro BLE.',
    '읽기 전용 확인: 전체 RGB 색상을 열 수 있는 콘서트 시스템 명령에 라이트스틱이 응답하는지 묻습니다. 색상은 바뀌지 않으며 결과는 BLE 로그에 남습니다.',
    '読み取り専用チェック：フルRGBカラーを解放できるコンサートシステムのコマンドにライトスティックが応答するか確認します。色は変わらず、結果はBLEログに残ります。'
  ],
  'seatDiagConnectFirst': [
    'Connect the lightstick first to run this test.',
    'Conecta el lightstick primero para correr esta prueba.',
    'Conecte o lightstick primeiro para rodar este teste.',
    '이 테스트를 실행하려면 먼저 라이트스틱을 연결하세요.',
    'このテストを実行するには先にライトスティックを接続してください。'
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
  'seatDiagRunning': [
    'Testing concert commands...',
    'Probando comandos de concierto...',
    'Testando comandos de concerto...',
    '콘서트 명령 테스트 중...',
    'コンサートコマンドをテスト中...'
  ],
  'seatDiagResponded': ['responded', 'respondió', 'respondeu', '응답함', '応答あり'],
  'seatDiagNoResponse': [
    'no response',
    'sin respuesta',
    'sem resposta',
    '응답 없음',
    '応答なし'
  ],
  'seatDiagNone': [
    'The lightstick did not answer any concert command. That is a clear result: this unit does not expose concert data over Bluetooth.',
    'El lightstick no respondió a ningún comando de concierto. Es un resultado claro: esta unidad no expone datos de concierto por Bluetooth.',
    'O lightstick não respondeu a nenhum comando de concerto. É um resultado claro: esta unidade não expõe dados de concerto por Bluetooth.',
    '라이트스틱이 어떤 콘서트 명령에도 응답하지 않았습니다. 명확한 결과입니다: 이 기기는 블루투스로 콘서트 데이터를 제공하지 않습니다.',
    'ライトスティックはどのコンサートコマンドにも応答しませんでした。明確な結果です：この個体はBluetoothでコンサートデータを公開していません。'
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
    'may not show the correct charge',
    'puede no indicar la carga correctamente',
    'pode não indicar a carga corretamente',
    '올바른 충전량을 표시하지 않을 수 있습니다',
    '正しい充電量を表示しない場合があります'
  ],
  'battery': [
    'Battery (beta)',
    'Batería (beta)',
    'Bateria (beta)',
    '배터리 (베타)',
    'バッテリー（ベータ）'
  ],
};
