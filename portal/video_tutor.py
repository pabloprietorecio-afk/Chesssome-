# Página del vídeo del tutor (/tutor/ y /en/tutor/): Google solo indexa un vídeo en una página dedicada a él.
# El vídeo es el de YouTube (canal de Pablo), que se carga solo cuando se pulsa ▶ (youtube-nocookie.com): hasta
# entonces se ve una imagen propia y no se pide nada a YouTube. El texto es la transcripción de lo que dice el tutor
# en el vídeo (los subtítulos corregidos el 3 dic 2026, assets/video/tutor-ia.{es,en}.vtt).

VIDEO_DATE = "2026-12-03"

VIDEO = {
    "es": {
        "yt": "xEswtjhwAY4", "thumb": "assets/video/tutor-ia-video.es.jpg", "name": "Tutor de ajedrez",
        "title": "Tutor de ajedrez con IA: vídeo de una partida explicada jugada a jugada · A Chess Way",
        "desc": "Vídeo de 1:43: el tutor IA de A Chess Way explica cada jugada de una partida real, enseña cuál era mejor y responde a una pregunta con la respuesta sobre el tablero.",
        "h1": "El tutor IA de A Chess Way, en vídeo",
        "lead": "Una partida real, comentada por el tutor de la app: qué hace cada jugada, qué jugada era mejor y por qué, y la respuesta a una pregunta, enseñada sobre el tablero.",
        "play": "Ver el vídeo", "consent": "Al pulsar se carga el reproductor de YouTube.",
        "yt_link": "Ver en YouTube",
        "chapters_h": "Capítulos",
        "chapters": [("0:00", "Lo que jugaste: Cc3"), ("0:12", "El rival captura: Axe3"), ("0:25", "Recuperas la pieza: fxe3 y d6"),
                     ("0:40", "Lo que era mejor: Axa7"), ("1:04", "Pregunta al tutor"), ("1:31", "La respuesta, sobre el tablero")],
        "text_h": "Lo que dice el tutor",
        "text": [
            "Con Cc3 sacas el caballo de b1, pero no resuelves que tu alfil de e3 sigue frente al alfil de h6, y dejas pasar la ocasión de capturar en a7.",
            "Axe3 captura tu alfil, y de paso el caballo de a7 deja de estar atacado. Ese alfil negro en e3 queda sin defensa y atacado por tu peón de f2.",
            "Con fxe3 recuperas la pieza al instante: capturas el alfil en e3 con el peón de f2 y el material queda igualado. d6 es una jugada tranquila del rival que abre su alfil de c8.",
            "Si hubieras jugado Axa7, estarías capturando el caballo de a7, que estaba sin defensa y alejado de sus compañeras. La torre de a8 puede atacar tu alfil, pero ya ganas una pieza.",
            "El rival respondería con b6 para atrapar tu alfil en a7. Ese peón está defendido, pero tu alfil aún tiene recursos.",
            "Pregunta: «¿Y por qué no se come el alfil con la torre en vez de atraparlo con el peón?»",
            "Si te refieres a que las negras podían haber capturado el alfil con la torre: sí que podían, pero les sale mal. Tras Txa7, la dama blanca va a d4 y ataca a la vez las dos torres negras, la de a7 y la de h8, y al final las blancas ganan material.",
        ],
        "more_h": "Más idiomas y más A Chess Way",
        "more": "En la portada tienes el mismo vídeo doblado a diez idiomas. Y si quieres practicar lo que explica el tutor, los temas tácticos traen problemas para resolver en el tablero.",
        "home": "Portada", "tactics": "Temas tácticos", "rules": "Reglas del ajedrez",
    },
    "en": {
        "yt": "x36dkdR--kA", "thumb": "assets/video/tutor-ia-video.en.jpg", "name": "Chess tutor",
        "title": "AI chess tutor: video of a game explained move by move · A Chess Way",
        "desc": "1:43 video: the A Chess Way AI tutor explains every move of a real game, shows what was better and answers a question with the answer shown on the board.",
        "h1": "The A Chess Way AI tutor, on video",
        "lead": "A real game, commented on by the app's tutor: what each move does, which move was better and why, and the answer to a question, shown on the board.",
        "play": "Watch the video", "consent": "Pressing play loads the YouTube player.",
        "yt_link": "Watch on YouTube",
        "chapters_h": "Chapters",
        "chapters": [("0:00", "What you played: Nc3"), ("0:12", "Your opponent captures: Bxe3"), ("0:19", "You win the piece back: fxe3 and d6"),
                     ("0:35", "What was better: Bxa7"), ("1:04", "Ask the tutor"), ("1:31", "The answer, on the board")],
        "text_h": "What the tutor says",
        "text": [
            "With Nc3 you develop the knight from b1, but your bishop on e3 is still facing the bishop on h6, and you miss the chance to capture on a7.",
            "Bxe3 grabs your bishop and frees the knight on a7. But that bishop is now hanging to your f2 pawn.",
            "With fxe3 you win the piece back right away, and material is level. d6 is a quiet move by your opponent that opens up the bishop on c8. Everything stays level, when you could have won a piece.",
            "If you had played Bxa7, you would have captured the knight on a7, which was undefended and cut off from its pieces. The rook on a8 can attack your bishop, but you are already a piece up.",
            "Your opponent would answer b6 to trap your bishop on a7. That pawn is defended, but your bishop still has resources.",
            "Question: “And why not take the bishop with the rook, instead of trapping it with the pawn?”",
            "If you mean that Black could have taken the bishop with the rook: yes, they could, but it goes badly for them. After Rxa7, the white queen goes to d4 and attacks both black rooks at once, on a7 and on h8, and White ends up winning material. That's why Black prefers b6 here.",
        ],
        "note": "Narrated in English; the app screens in this recording are in Spanish.",
        "more_h": "More languages and more A Chess Way",
        "more": "The home page has the same video dubbed into ten languages. And if you want to practise what the tutor explains, the tactical themes come with puzzles to solve on the board.",
        "home": "Home", "tactics": "Tactical themes", "rules": "Chess rules",
    },
}

VIDEO_CSS = """
.yt-box { position: relative; aspect-ratio: 16 / 9; border-radius: 18px; overflow: hidden; background: #2b2540; margin: 26px 0 10px; }
.yt-box img, .yt-box iframe { position: absolute; inset: 0; width: 100%; height: 100%; border: 0; object-fit: cover; }
.yt-box button { position: absolute; inset: 0; width: 100%; height: 100%; border: 0; padding: 0; background: transparent; cursor: pointer; }
.yt-box .yt-play { position: absolute; left: 50%; top: 50%; transform: translate(-50%, -50%); display: inline-flex; align-items: center; gap: 10px;
  background: #f0872a; color: #fff; font-weight: 700; font-size: 1.05rem; padding: 14px 24px; border-radius: 999px; box-shadow: 0 8px 22px rgba(43,37,64,.35); }
.yt-note { font-size: .86rem; color: var(--muted, #5d5674); }
.chapters { list-style: none; padding: 0; display: grid; gap: 6px; }
.chapters time { display: inline-block; min-width: 3.2em; font-weight: 700; font-variant-numeric: tabular-nums; }
"""
