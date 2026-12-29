"use strict";

function createComicPose(shot, canvas, portrait, reduced) {
  const context = canvas.getContext("2d");
  let visible = false;
  let frame = 0;
  let previous = 0;
  let time = 0;
  let look = 0;
  let lookTarget = 0;
  let nodAt = -Infinity;

  function draw() {
    const { width, height } = canvas;
    const speaking = shot.dataset.dialogue === "speaking";
    const nodPhase = (time - nodAt) / .66;
    const nod = nodPhase >= 0 && nodPhase <= 1 ? Math.sin(Math.PI * nodPhase) : 0;
    const breath = Math.sin(time * 1.46);
    const drift = Math.sin(time * 1.12) * 4.5 + look * 9 + nod * 6;
    const emphasis = speaking ? Math.sin(time * 6.2) * 1.8 : 0;
    const rowPosition = (y) => y + (1 - y / height) ** 1.65 * (3 - breath * 3 + nod * 8 + emphasis);

    context.clearRect(0, 0, width, height);
    for (let y = 0; y < height; y += 6) {
      const end = Math.min(y + 6, height);
      const weight = (1 - (y + end) / (2 * height)) ** 1.3;
      const stretch = 1 + (breath * .012 + nod * .008) * weight;
      const rowWidth = width * stretch;
      const x = (width - rowWidth) / 2 + drift * weight;
      const top = Math.round(rowPosition(y));
      const bottom = Math.round(rowPosition(end));
      context.drawImage(portrait, 0, y, width, end - y, x, top, rowWidth, bottom - top);
    }
    shot.style.setProperty("--tail-drift", `${(drift * .16).toFixed(2)}px`);
  }

  function animate(now) {
    frame = requestAnimationFrame(animate);
    if (now - previous < 31) return;
    const delta = Math.min((now - previous) / 1000, .06);
    previous = now;
    time += delta;
    look += (lookTarget - look) * Math.min(1, delta * 5);
    draw();
  }

  function sync() {
    cancelAnimationFrame(frame);
    const playing = context && visible && !reduced() && !document.hidden
      && portrait.complete && portrait.naturalWidth > 0;
    if (playing) {
      draw();
      previous = performance.now();
      frame = requestAnimationFrame(animate);
    } else {
      shot.style.removeProperty("--tail-drift");
    }
    canvas.hidden = !playing;
    portrait.hidden = Boolean(playing);
  }

  portrait.addEventListener("load", sync);
  document.addEventListener("visibilitychange", sync);
  return {
    setVisible(value) {
      if (visible === value) return;
      visible = value;
      lookTarget = 0;
      sync();
    },
    sync,
    lookAt(value) { lookTarget = value; },
    nod() { nodAt = time; },
  };
}
