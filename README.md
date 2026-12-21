# Gallery

A minimal, dark Flutter web gallery for square digital art. No text, just the art.

## Adding art

1. Put your PNGs in **`docs/art/`** (any file names).
2. Commit and push.

A GitHub Action (`.github/workflows/update-gallery.yml`) then makes small
thumbnails in `docs/art/thumbs/` and refreshes `docs/art/manifest.json`,
which is what the site reads. Newest art shows first. Deleting a PNG removes
it from the gallery the same way.

To refresh without GitHub (for example to preview locally):

```sh
pip install pillow
python3 tools/update_gallery.py
python3 -m http.server --directory docs   # then open http://localhost:8000
```

## Publishing on GitHub Pages

1. Push this folder to a GitHub repository.
2. **Settings → Pages → Build and deployment**: Source *Deploy from a branch*,
   branch `main`, folder **`/docs`**.
3. **Settings → Actions → General → Workflow permissions**: choose
   *Read and write permissions* so the action can commit thumbnails.

The site works at any address, including `https://<you>.github.io/<repo>/`.

## Changing the app

The whole app is `lib/main.dart`. After editing it, rebuild into `docs/`
(your art is kept):

```sh
./build.sh
```

## How it behaves

- Grid of square tiles on black: 2 columns on phones, up to 5 on wide screens.
- Click or tap a piece to view it full screen at full resolution.
- In the viewer: swipe or use ← / → to move between pieces, pinch or scroll to
  zoom, and Esc, ✕, or a tap outside the art to close.
