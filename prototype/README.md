# GoPad design app

A web prototype for trying GoPad's design before it is built in Godot. It is not part of the engine.

Open it by serving this folder, for example `python -m http.server 8765 --directory prototype`, then visit `http://localhost:8765`.

## Adding a part

1. Create `parts/<name>.js` and push one entry to `GoPadParts`:

```js
GoPadParts.push({
  id: 'terrain', name: 'Terrain', icon: 'mountain',   // icon: any Tabler icon name
  status: 'Ready to review', note: 'Paint hills and grass',
  tab: false,                                          // true adds it to the bottom bar
  mount(el, api) { el.innerHTML = '...'; }             // runs each time the part opens
});
```

2. Add its `<script>` tag beside the others in `index.html`.

It then appears under **More > Design parts**. Without `mount`, it is listed as planned.

`api` offers `selected()` (its type), `object()`, `project()`, `change(fn)` (undoable), `picture(type)`, `icon(name)`, `escape(text)`, `toast(text)` and `go(mode)`.

`app.js` holds the shared shell plus Scene, Script and Play. `index.html` holds the layout and theme.
