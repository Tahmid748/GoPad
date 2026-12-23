// The Model part. For now a placeholder; replace mount() with the real design later.
GoPadParts.push({
  id: 'Model', name: '3D modeller', icon: 'vector-triangle', tab: true, status: 'Planned', note: 'Reshape objects inside your level',
  mount(el, api) {
    const o = api.selected();
    el.innerHTML = `<div class="soon"><img src="${api.picture(o || 'crate')}" alt=""><h2>Shape editing comes later</h2>
      <p>You'll reshape objects here, right inside your level: tap a face, then pull, shrink, cut or color it.</p>
      <button class="fill" data-mode="Scene">Back to Scene</button></div>`;
  }
});
