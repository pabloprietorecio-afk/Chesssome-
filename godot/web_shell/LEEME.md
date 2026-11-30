# Pantalla de carga de la demo web

`shell.html` es la página de la exportación «Web Demo» (`html/custom_html_shell`), hecha a partir de la de Godot
4.7.2 (`godot.html` de las plantillas web) con la carga a nuestra manera: la animación de espera de la app
(`espera/caballo_1.ogv`, el caballo del logo) sobre el lila de la app, y una barra con los MB descargados.

- `espera.mp4` (H.264) y `espera.webm` (VP9) salen de `espera/caballo_1.ogv` con ffmpeg (360 × 360, sin sonido);
  `espera.jpg`, su primer fotograma, para quien tiene las animaciones reducidas. Los navegadores no reproducen
  Ogg Theora de forma fiable, por eso se convierten.
- La CI (`.github/workflows/web.yml`) los copia junto a `index.html`. Esta carpeta no va en el .pck (`.gdignore` y
  `exclude_filter`).
- Como la intro y las esperas de la app, el vídeo es de PixVerse: confirmar sus términos de uso comercial antes de
  publicar.
