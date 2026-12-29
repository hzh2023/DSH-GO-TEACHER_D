'use strict';

(() => {
  const root = document.documentElement;
  const query = new URLSearchParams(location.search);
  const media = matchMedia('(prefers-reduced-motion: reduce)');
  const scene = window.companionScene;
  const props = Object.fromEntries(['snack', 'play', 'rest'].map((id) => [id, document.getElementById(`prop-${id}`)]));
  const post = (packet) => window.DshCompanion?.postMessage(JSON.stringify(packet));

  // Scheme B (暗潮午夜海): 100% original ziwuu D 老师 + 2x sub-pixel clean matte +
  // silhouette cyan rim-light + Satsuei water caustics + 140-slice fluid cobalt whale tail +
  // midnight deep-sea cinema background + foreground soft-focus bokeh.
  const shot = document.createElement('div');
  shot.className = 'comic-shot';
  shot.setAttribute('aria-hidden', 'true');

  const stageCanvas = document.createElement('canvas');
  stageCanvas.className = 'comic-cinema';
  const ctx = stageCanvas.getContext('2d');

  const cue = document.createElement('span');
  cue.className = 'comic-cue';
  cue.textContent = '!';
  shot.append(stageCanvas, cue);
  document.getElementById('stage').before(shot);

  // Offscreen compositing buffers for crisp Anime Satsuei lighting clipped strictly to character/tail
  const charBuf = document.createElement('canvas');
  const charCtx = charBuf.getContext('2d');
  const tailBuf = document.createElement('canvas');
  const tailCtx = tailBuf.getContext('2d');

  const bgImg = new Image();
  const portraitImg = new Image();
  const rimImg = new Image();
  const tailImg = new Image();

  let paused = false;
  let covered = false;
  let mood = 'idle';
  let speechUntil = 0;
  let frame = 0;
  let previous = 0;
  let simTime = 0;
  let activity = 'idle';
  let activityTimer;
  let bottomInset = 56;

  // Responsive viewport dimensions in CSS pixels & DPR
  let viewW = innerWidth || 390;
  let viewH = innerHeight || 844;
  let dpr = Math.min(window.devicePixelRatio || 1, 2);

  // Organic spring physics & camera parallax
  let lookX = 0;
  let lookY = 0;
  let targetLookX = 0;
  let targetLookY = 0;
  let flickEnergy = 0;
  let flickVel = 0;
  let nodEnergy = 0;
  let nodVel = 0;
  let mouthEnergy = 0;
  let bubbleSpawnAcc = 0;
  let lastFlukeTip = { x: 300, y: 480 };
  let lastPortraitBounds = { left: 40, top: 220, right: 350, bottom: 720, width: 310, height: 500 };

  const isBare = () => root.dataset.bare === '1' || query.get('bare') === '1';
  const reduced = () => query.get('reduceMotion') === '1' || media.matches;
  const moving = () => !paused && !document.hidden && !reduced();

  // Multi-depth underwater particles (normalized 0..1 coordinates for any screen size)
  const midBubbles = Array.from({ length: 24 }, (_, i) => ({
    u: ((i * 89 + 40) % 720) / 720,
    v: ((i * 137) % 1280) / 1280,
    r: 1.4 + (i % 4) * 0.85,
    vy: 0.012 + (i % 5) * 0.005,
    phase: i * 1.13,
    alpha: 0.16 + (i % 3) * 0.10,
  }));

  const fgBokeh = Array.from({ length: 14 }, (_, i) => ({
    u: ((i * 131 + 30) % 720) / 720,
    v: ((i * 173 + 80) % 1280) / 1280,
    r: 6 + (i % 5) * 4.8,
    vy: 0.007 + (i % 4) * 0.0035,
    phase: i * 1.7,
    alpha: 0.068 + (i % 3) * 0.038,
  }));

  const trailBubbles = [];
  function spawnTrailBubble(x, y, burst = 1) {
    for (let i = 0; i < burst; i++) {
      trailBubbles.push({
        x: x + (Math.random() - 0.5) * 20,
        y: y + (Math.random() - 0.5) * 16,
        r: 1.3 + Math.random() * 2.6,
        vy: 18 + Math.random() * 22,
        vx: (Math.random() - 0.5) * 11,
        life: 1.0,
        phase: Math.random() * Math.PI * 2,
      });
    }
  }

  root.dataset.tod = 'night';

  function resizeStage() {
    viewW = Math.max(240, innerWidth || 390);
    viewH = Math.max(360, innerHeight || 844);
    dpr = Math.min(window.devicePixelRatio || 1, 2);
    const cw = Math.round(viewW * dpr);
    const ch = Math.round(viewH * dpr);
    if (stageCanvas.width !== cw || stageCanvas.height !== ch) {
      stageCanvas.width = cw;
      stageCanvas.height = ch;
    }
    if (tailBuf.width !== cw || tailBuf.height !== ch) {
      tailBuf.width = cw;
      tailBuf.height = ch;
    }
    scene.resize();
  }

  function setFrame(bottom) {
    if (Number.isFinite(bottom)) {
      bottomInset = Math.max(0, bottom);
      shot.style.setProperty('--comic-bottom', `${bottomInset}px`);
    }
  }

  // --- Pass 1: Scheme B (暗潮午夜海) Deep-Sea Painted Background + Volumetric Shafts ---
  function drawMidnightBackground(t) {
    if (isBare()) {
      ctx.clearRect(0, 0, viewW, viewH);
      return;
    }
    const px = -lookX * 10;
    const py = -lookY * 6 + Math.sin(t * 0.55) * 2.5;
    const zoom = 1.055 + Math.sin(t * 0.35) * 0.007;

    if (bgImg.complete && bgImg.naturalWidth) {
      // Aspect-fill cover scaling
      const scale = Math.max(viewW / bgImg.naturalWidth, viewH / bgImg.naturalHeight) * zoom;
      const bw = bgImg.naturalWidth * scale;
      const bh = bgImg.naturalHeight * scale;
      const bx = (viewW - bw) * 0.5 + px;
      const by = (viewH - bh) * 0.5 + py;
      ctx.drawImage(bgImg, bx, by, bw, bh);
    } else {
      ctx.fillStyle = '#061529';
      ctx.fillRect(0, 0, viewW, viewH);
    }

    // Scheme B Midnight Deep-Sea Cinema Grade (calm, immersive, non-glaring)
    const ng = ctx.createLinearGradient(0, 0, 0, viewH);
    ng.addColorStop(0, 'rgba(4, 14, 34, 0.54)');
    ng.addColorStop(0.55, 'rgba(5, 16, 38, 0.66)');
    ng.addColorStop(1, 'rgba(3, 10, 24, 0.84)');
    ctx.fillStyle = ng;
    ctx.fillRect(0, 0, viewW, viewH);

    // Subtle overhead drifting midnight moonlit shafts
    ctx.save();
    ctx.globalCompositeOperation = 'screen';
    const rays = [
      { u: 0.25, w: 0.13, tilt: 0.24, a: 0.044, f: 0.42 },
      { u: 0.49, w: 0.20, tilt: 0.16, a: 0.052, f: 0.31 },
      { u: 0.71, w: 0.12, tilt: 0.06, a: 0.040, f: 0.49 },
      { u: 0.87, w: 0.15, tilt: -0.04, a: 0.032, f: 0.37 },
    ];
    for (let i = 0; i < rays.length; i++) {
      const r = rays[i];
      const sway = Math.sin(t * r.f + i * 1.9) * 0.032;
      const pulse = 0.72 + 0.28 * Math.sin(t * (r.f * 1.4) + i * 2.3);
      ctx.save();
      ctx.translate(r.u * viewW - lookX * 14, -viewH * 0.05);
      ctx.rotate(r.tilt + sway);
      const rg = ctx.createLinearGradient(0, 0, 0, viewH * 0.78);
      const ca = (r.a * pulse).toFixed(3);
      rg.addColorStop(0, `rgba(175, 240, 255, ${ca})`);
      rg.addColorStop(0.55, `rgba(110, 205, 255, ${(r.a * pulse * 0.42).toFixed(3)})`);
      rg.addColorStop(1, 'rgba(110, 205, 255, 0)');
      ctx.fillStyle = rg;
      const rw = r.w * viewW;
      ctx.fillRect(-rw * 0.5, 0, rw, viewH * 0.78);
      ctx.restore();
    }
    ctx.restore();

    // Distant slow gliding whale silhouette in the midnight abyss
    const whaleCycle = (t * 0.028) % 1;
    const wx = -90 + whaleCycle * (viewW + 180);
    const wy = viewH * 0.23 + Math.sin(t * 0.6) * 8 - lookY * 4;
    const wAlpha = Math.sin(whaleCycle * Math.PI) * 0.16;
    if (wAlpha > 0.01) {
      ctx.save();
      ctx.globalAlpha = wAlpha;
      ctx.translate(wx, wy);
      ctx.scale(0.62, 0.62);
      ctx.fillStyle = '#1E4B85';
      ctx.beginPath();
      ctx.moveTo(0, 0);
      ctx.bezierCurveTo(26, -16, 76, -14, 108, 2);
      ctx.bezierCurveTo(120, 8, 132, 3, 142, -8);
      ctx.bezierCurveTo(140, 4, 138, 10, 144, 17);
      ctx.bezierCurveTo(130, 11, 120, 11, 104, 13);
      ctx.bezierCurveTo(68, 22, 24, 18, 0, 0);
      ctx.closePath();
      ctx.fill();
      ctx.restore();
    }
  }

  // --- Pass 2: 140-Slice Continuous Spline-Skinned Cobalt Whale Tail ---
  function drawSkinnedFluidTail(t, speaking, portraitW, portraitH, pivotX, baseBottomY, driftX, bobY) {
    if (!tailImg.complete || !tailImg.naturalWidth) return;

    const moodAmp = speaking ? 1.30 : mood === 'thinking' ? 0.65 : 1.0;
    const moodSpd = speaking ? 1.24 : mood === 'thinking' ? 0.72 : 1.0;

    const N = 140;
    const totalLen = portraitW * 0.53;
    const stepLen = totalLen / N;
    const rootX = pivotX + portraitW * 0.015 + driftX * 0.45;
    const rootY = baseBottomY - portraitH * 0.24 + bobY * 0.75;

    const w = t * moodSpd * 1.44;
    const spine = new Array(N + 1);
    let cx = rootX;
    let cy = rootY;
    spine[0] = { x: cx, y: cy, ang: 0.16 };

    for (let i = 1; i <= N; i++) {
      const u = i / N;
      const bendU = u < 0.72 ? u : 0.72 + (u - 0.72) * 0.55;
      const baseCurve = 0.22 - 1.42 * Math.pow(bendU, 1.18);
      const primaryWave = Math.sin(w - u * 2.95) * (0.04 + 0.26 * Math.pow(u, 1.45)) * moodAmp;
      const harmonicWave = Math.sin(w * 0.56 - u * 1.75 + 0.9) * 0.065 * u * moodAmp;
      const impulseWave = flickEnergy * Math.sin(u * 2.3 - 0.25) * 0.22;
      const lift = speaking ? 0.15 : 0.0;
      const ang = baseCurve - lift * (0.12 + 0.24 * u) + primaryWave + harmonicWave + impulseWave;
      cx += Math.cos(ang) * stepLen;
      cy += Math.sin(ang) * stepLen;
      spine[i] = { x: cx, y: cy, ang };
    }

    lastFlukeTip = spine[N - 10];

    tailCtx.setTransform(dpr, 0, 0, dpr, 0, 0);
    tailCtx.clearRect(0, 0, viewW, viewH);
    const srcW = tailImg.naturalWidth;
    const srcH = tailImg.naturalHeight;
    const sliceSrcW = srcW / N;
    const dstH = portraitW * 0.465;

    tailCtx.save();
    tailCtx.imageSmoothingEnabled = true;
    tailCtx.imageSmoothingQuality = 'high';
    for (let i = 0; i < N; i++) {
      const p0 = spine[i];
      const p1 = spine[i + 1];
      const mx = (p0.x + p1.x) * 0.5;
      const my = (p0.y + p1.y) * 0.5;
      const segAng = Math.atan2(p1.y - p0.y, p1.x - p0.x);
      const segLen = Math.hypot(p1.x - p0.x, p1.y - p0.y);
      const u = i / N;
      const flukeFlare = u > 0.68 ? 1 + Math.sin(w - u * 3.1) * 0.025 * moodAmp : 1;

      tailCtx.save();
      tailCtx.translate(mx, my);
      tailCtx.rotate(segAng);
      tailCtx.drawImage(
        tailImg,
        i * sliceSrcW, 0, sliceSrcW + 0.85, srcH,
        -segLen * 0.5 - 0.45, -dstH * 0.5 * flukeFlare,
        segLen + 1.05, dstH * flukeFlare
      );
      tailCtx.restore();
    }

    // Clip Scheme B midnight underwater ambient lighting & caustics strictly onto painted tail
    tailCtx.globalCompositeOperation = 'source-atop';
    tailCtx.fillStyle = 'rgba(6, 22, 54, 0.36)';
    tailCtx.fillRect(0, 0, viewW, viewH);
    const cg = tailCtx.createLinearGradient(
      rootX + Math.sin(t * 0.9) * 32,
      rootY - dstH * 0.5,
      rootX + totalLen,
      rootY + dstH * 0.4
    );
    cg.addColorStop(0, 'rgba(156, 232, 255, 0.20)');
    cg.addColorStop(0.45, 'rgba(125, 211, 252, 0.04)');
    cg.addColorStop(0.75, 'rgba(147, 224, 255, 0.14)');
    cg.addColorStop(1, 'rgba(8, 28, 66, 0.26)');
    tailCtx.fillStyle = cg;
    tailCtx.fillRect(0, 0, viewW, viewH);
    tailCtx.restore();

    ctx.save();
    ctx.shadowColor = 'rgba(3, 12, 32, 0.55)';
    ctx.shadowBlur = 16;
    ctx.shadowOffsetY = 6;
    ctx.drawImage(tailBuf, 0, 0, tailBuf.width, tailBuf.height, 0, 0, viewW, viewH);
    ctx.restore();
  }

  // --- Pass 3: 100% Original Ziwuu D 老师 + Midnight Satsuei Rim-Light & Water Caustics ---
  function drawZiwuuCharacter(t, speaking) {
    if (!portraitImg.complete || !portraitImg.naturalWidth) return;
    const pw = portraitImg.naturalWidth;
    const ph = portraitImg.naturalHeight;
    if (charBuf.width !== pw || charBuf.height !== ph) {
      charBuf.width = pw;
      charBuf.height = ph;
    }

    charCtx.clearRect(0, 0, pw, ph);
    charCtx.globalCompositeOperation = 'source-over';
    charCtx.drawImage(portraitImg, 0, 0, pw, ph);

    // Anime Satsuei lighting clipped strictly to original ziwuu silhouette
    charCtx.save();
    charCtx.globalCompositeOperation = 'source-atop';

    // 1) Cool midnight ocean ambient wash unifying skin, white shirt & dark navy suit with scene
    const ambGrad = charCtx.createLinearGradient(0, 0, 0, ph);
    ambGrad.addColorStop(0, 'rgba(20, 68, 138, 0.25)');
    ambGrad.addColorStop(0.55, 'rgba(10, 34, 78, 0.33)');
    ambGrad.addColorStop(1, 'rgba(4, 15, 38, 0.62)');
    charCtx.fillStyle = ambGrad;
    charCtx.fillRect(0, 0, pw, ph);

    // 2) Animated soft underwater caustic dapples across hair & shoulders
    for (let k = 0; k < 3; k++) {
      const cx = pw * (0.28 + k * 0.24) + Math.sin(t * (0.65 + k * 0.22) + k * 2.1) * 48;
      const cy = ph * (0.14 + k * 0.24) + Math.cos(t * 0.5 + k) * 20;
      const rad = 165 + k * 38;
      const cg = charCtx.createRadialGradient(cx, cy, 8, cx, cy, rad);
      cg.addColorStop(0, 'rgba(170, 242, 255, 0.09)');
      cg.addColorStop(0.5, 'rgba(105, 208, 255, 0.035)');
      cg.addColorStop(1, 'rgba(105, 208, 255, 0)');
      charCtx.fillStyle = cg;
      charCtx.fillRect(0, 0, pw, ph);
    }

    // 3) Smooth bottom deep-sea atmospheric fade along lower suit hem
    const botFade = charCtx.createLinearGradient(0, ph * 0.78, 0, ph);
    botFade.addColorStop(0, 'rgba(4, 16, 38, 0)');
    botFade.addColorStop(1, 'rgba(4, 14, 34, 0.74)');
    charCtx.fillStyle = botFade;
    charCtx.fillRect(0, ph * 0.78, pw, ph * 0.22);

    // 4) Exact silhouette-hugging cyan-blue underwater rim light in screen blend mode
    if (rimImg.complete && rimImg.naturalWidth) {
      charCtx.globalCompositeOperation = 'screen';
      charCtx.globalAlpha = 0.60 * (0.88 + 0.12 * Math.sin(t * 1.6));
      charCtx.drawImage(rimImg, 0, 0, pw, ph);
    }
    charCtx.restore();

    // Responsive framing anchored cleanly above --comic-bottom
    const usableH = Math.max(240, viewH - bottomInset - 54);
    const targetW = Math.min(viewW * 0.92, 440, usableH * (pw / ph) * 0.92);
    const targetH = targetW * (ph / pw);

    const breath = Math.sin(t * 1.35);
    const floatX = Math.sin(t * 0.80) * 3.0 + lookX * 9.0;
    const bobY = -breath * 3.2 + nodEnergy * 6.0 + (speaking ? Math.sin(t * 6.2) * (1.2 + mouthEnergy * 1.4) : 0);
    const pivotX = viewW * 0.5 - viewW * 0.03 + floatX;
    const baseBottomY = viewH - Math.max(0, bottomInset - 36);
    const tiltRad = lookX * 0.017 + Math.sin(t * 0.72) * 0.008 + nodEnergy * 0.011;
    const scaleX = 1 + breath * 0.0055;
    const scaleY = 1 + breath * 0.0085 - nodEnergy * 0.006;

    // Draw tail right behind D 老师 before painting character
    drawSkinnedFluidTail(t, speaking, targetW, targetH, pivotX, baseBottomY, floatX, bobY);

    ctx.save();
    ctx.imageSmoothingEnabled = true;
    ctx.imageSmoothingQuality = 'high';
    ctx.shadowColor = 'rgba(64, 158, 255, 0.28)';
    ctx.shadowBlur = 18;
    ctx.shadowOffsetY = -3;

    ctx.translate(pivotX, baseBottomY + bobY);
    ctx.rotate(tiltRad);
    ctx.scale(scaleX, scaleY);
    ctx.drawImage(charBuf, -targetW * 0.5, -targetH, targetW, targetH);
    ctx.restore();

    lastPortraitBounds = {
      left: pivotX - targetW * 0.44,
      right: pivotX + targetW * 0.44,
      top: baseBottomY - targetH,
      bottom: baseBottomY,
      width: targetW * 0.88,
      height: targetH,
    };
  }

  // --- Pass 4: Mid-ground Rising Bubbles + Foreground Soft-Focus Bokeh ---
  function drawMidBubbles(dt, t) {
    for (const b of midBubbles) {
      b.v -= b.vy * dt;
      if (b.v < -0.02) {
        b.v = 1.02;
        b.u = (b.u + 0.23) % 1;
      }
      const bx = b.u * viewW + Math.sin(t * 1.4 + b.phase) * 7 - lookX * 5;
      const by = b.v * viewH;
      ctx.save();
      ctx.globalAlpha = b.alpha;
      ctx.strokeStyle = '#CBEFFF';
      ctx.lineWidth = 1.1;
      ctx.beginPath();
      ctx.arc(bx, by, b.r, 0, Math.PI * 2);
      ctx.stroke();
      ctx.fillStyle = 'rgba(255,255,255,0.45)';
      ctx.beginPath();
      ctx.arc(bx - b.r * 0.3, by - b.r * 0.3, b.r * 0.28, 0, Math.PI * 2);
      ctx.fill();
      ctx.restore();
    }
  }

  function drawForegroundLayer(dt, t) {
    for (let i = trailBubbles.length - 1; i >= 0; i--) {
      const b = trailBubbles[i];
      b.y -= b.vy * dt;
      b.x += (b.vx + Math.sin(t * 4.2 + b.phase) * 10) * dt;
      b.life -= dt * 0.50;
      if (b.life <= 0) {
        trailBubbles.splice(i, 1);
        continue;
      }
      ctx.save();
      ctx.globalAlpha = Math.min(1, b.life) * 0.70;
      ctx.strokeStyle = '#D4F3FF';
      ctx.lineWidth = 1.25;
      ctx.beginPath();
      ctx.arc(b.x, b.y, b.r, 0, Math.PI * 2);
      ctx.stroke();
      ctx.fillStyle = 'rgba(255,255,255,0.62)';
      ctx.beginPath();
      ctx.arc(b.x - b.r * 0.32, b.y - b.r * 0.32, b.r * 0.28, 0, Math.PI * 2);
      ctx.fill();
      ctx.restore();
    }

    ctx.save();
    ctx.globalCompositeOperation = 'screen';
    for (const p of fgBokeh) {
      p.v -= p.vy * dt;
      if (p.v < -0.04) {
        p.v = 1.04;
        p.u = (p.u + 0.29) % 1;
      }
      const px = p.u * viewW + Math.sin(t * 0.75 + p.phase) * 14 + lookX * 18;
      const py = p.v * viewH + lookY * 10;
      const rg = ctx.createRadialGradient(px, py, 0, px, py, p.r);
      rg.addColorStop(0, `rgba(215, 248, 255, ${(p.alpha * 1.45).toFixed(3)})`);
      rg.addColorStop(0.55, `rgba(128, 218, 255, ${(p.alpha * 0.65).toFixed(3)})`);
      rg.addColorStop(1, 'rgba(128, 218, 255, 0)');
      ctx.fillStyle = rg;
      ctx.beginPath();
      ctx.arc(px, py, p.r, 0, Math.PI * 2);
      ctx.fill();
    }

    if (!isBare()) {
      const haze = ctx.createLinearGradient(0, 0, viewW, viewH * 0.75);
      haze.addColorStop(0, 'rgba(90, 170, 255, 0.05)');
      haze.addColorStop(0.5, 'rgba(25, 78, 160, 0.02)');
      haze.addColorStop(1, 'rgba(0, 0, 0, 0)');
      ctx.fillStyle = haze;
      ctx.fillRect(0, 0, viewW, viewH);
    }
    ctx.restore();
  }

  function renderFrame(dt, now) {
    const speaking = mood === 'speaking' || now < speechUntil;
    shot.dataset.dialogue = speaking ? 'speaking' : mood;

    if (dt > 0) {
      simTime += dt;
      flickVel += (-14.5 * flickEnergy - 3.9 * flickVel) * dt;
      flickEnergy += flickVel * dt;

      nodVel += (-26.0 * nodEnergy - 6.2 * nodVel) * dt;
      nodEnergy += nodVel * dt;

      mouthEnergy = Math.max(0, mouthEnergy - dt * 3.5);
      lookX += (targetLookX - lookX) * Math.min(1, dt * 4.5);
      lookY += (targetLookY - lookY) * Math.min(1, dt * 4.5);

      bubbleSpawnAcc += dt * (speaking ? 1.6 : 0.65);
      if (bubbleSpawnAcc > 1.0) {
        bubbleSpawnAcc = 0;
        spawnTrailBubble(lastFlukeTip.x, lastFlukeTip.y, 1);
      }
    }

    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    drawMidnightBackground(simTime);
    drawMidBubbles(dt, simTime);
    drawZiwuuCharacter(simTime, speaking);
    drawForegroundLayer(dt, simTime);
  }

  function animate(now) {
    const dt = Math.min((now - previous) / 1000, 0.05);
    previous = now;
    renderFrame(dt, now);
    scene.step(dt, 0);
    frame = requestAnimationFrame(animate);
  }

  function sync() {
    cancelAnimationFrame(frame);
    const play = moving();
    root.dataset.motion = play ? 'full' : 'reduced';
    resizeStage();
    scene.configure({ night: true, reducedMotion: !play });
    if (play) {
      previous = performance.now();
      frame = requestAnimationFrame(animate);
    } else {
      renderFrame(0, performance.now());
      scene.step(0, 0);
    }
  }

  function propEffect(id) {
    const rect = props[id]?.getBoundingClientRect();
    if (rect && moving()) scene.marks.bubbles(rect.x + rect.width / 2, rect.y + rect.height / 2);
  }

  function setActivity(name, duration) {
    const next = props[name] ? name : 'idle';
    clearTimeout(activityTimer);
    if (next !== 'idle' && duration > 0) activityTimer = setTimeout(() => setActivity('idle', 0), duration);
    if (activity === next) return;
    activity = next;
    props.snack?.classList.toggle('warm', next === 'snack');
    props.play?.classList.toggle('lively', next === 'play');
    props.rest?.classList.toggle('resting', next === 'rest');
    post({ type: 'activity', name: next });
    propEffect(next);
  }

  const warm = 'rgb(242, 213, 172)';
  const portraitRect = () => lastPortraitBounds;
  const contains = (rect, x, y) => x >= rect.left && x <= rect.right && y >= rect.top && y <= rect.bottom;
  const propAt = (x, y) => Object.keys(props).find((id) => props[id] && contains(props[id].getBoundingClientRect(), x, y));
  const mouth = () => {
    const rect = portraitRect();
    return [rect.left + rect.width * 0.50, rect.top + rect.height * 0.37];
  };

  function react() {
    if (!moving()) return;
    nodVel += 4.2;
    flickVel += 3.6;
    spawnTrailBubble(lastFlukeTip.x, lastFlukeTip.y, 5);
    cue.classList.remove('pop');
    void cue.offsetWidth;
    cue.classList.add('pop');
  }

  let press;
  shot.addEventListener('pointerdown', (event) => {
    if (covered || !event.isPrimary) return;
    const { clientX: x, clientY: y, pointerId: id } = event;
    press = { x, y, id, at: event.timeStamp, prop: propAt(x, y), dragging: false };
    shot.setPointerCapture(id);
  });
  shot.addEventListener('pointermove', (event) => {
    const { clientX: x, clientY: y, pointerId: id } = event;
    targetLookX = Math.max(-1, Math.min(1, (x / Math.max(1, innerWidth) - 0.5) * 2));
    targetLookY = Math.max(-1, Math.min(1, (y / Math.max(1, innerHeight) - 0.5) * 2));
    if (press?.id !== id || press.prop !== 'snack') return;
    if (Math.hypot(x - press.x, y - press.y) > 14) press.dragging = true;
    if (press.dragging && moving()) scene.hold(x, y, warm);
  });
  shot.addEventListener('pointerleave', () => {
    targetLookX = 0;
    targetLookY = 0;
  });
  function finishPress(event) {
    const start = press;
    if (!start || start.id !== event.pointerId) return;
    press = null;
    scene.drop();
    if (covered || event.type !== 'pointerup') return;
    const { clientX: x, clientY: y } = event;
    if (start.dragging) {
      const target = mouth();
      if (Math.hypot(x - target[0], y - target[1]) < 65) {
        if (moving()) scene.marks.toss([x, y], target, warm, { arc: 8, life: 0.28 });
        react();
        post({ type: 'object', id: 'snack' });
      } else if (moving() && props.snack) {
        const rect = props.snack.getBoundingClientRect();
        scene.marks.toss([x, y], [rect.x + rect.width / 2, rect.y + rect.height / 2], warm, { shrink: false });
      }
      return;
    }
    if (Math.hypot(x - start.x, y - start.y) > 16) return;
    if (start.prop && propAt(x, y) === start.prop) {
      post({ type: 'object', id: start.prop });
      return;
    }
    if (!contains(portraitRect(), x, y)) {
      if (moving()) scene.marks.ripple(x, y);
      return;
    }
    react();
    post({ type: 'touch', zone: 'head', kind: event.timeStamp - start.at > 420 ? 'pat' : 'tap' });
  }
  for (const event of ['pointerup', 'pointercancel', 'lostpointercapture']) {
    shot.addEventListener(event, finishPress);
  }

  const commands = {
    frame: ({ bottom }) => setFrame(bottom),
    mood: (packet) => {
      if (mood === packet.mood) return;
      mood = packet.mood;
      if (mood === 'speaking') flickVel += 2.0;
      post({ type: 'mood', mood });
    },
    say: ({ chars }) => {
      speechUntil = performance.now() + Math.min(4500, (chars || 0) * 85);
      flickVel += 1.6;
    },
    loudness: ({ levels, frameMs }) => {
      speechUntil = performance.now() + (levels?.length || 0) * (frameMs || 40);
      mouthEnergy = Math.min(1, mouthEnergy + 0.5);
    },
    mouth: ({ value }) => {
      if ((value || 0) > 0.05) {
        speechUntil = Math.max(speechUntil, performance.now() + 260);
        mouthEnergy = Math.max(mouthEnergy, Math.min(1, value));
      }
    },
    quiet: () => { speechUntil = 0; mouthEnergy = 0; },
    beat: () => { nodVel += 3.2; flickVel += 1.4; },
    emotion: ({ name }) => {
      if (name === 'surprised' || name === 'happy') react();
    },
    action: ({ name }) => {
      if (name === 'tail') {
        flickVel += 3.8;
        spawnTrailBubble(lastFlukeTip.x, lastFlukeTip.y, 4);
      } else {
        nodVel += 3.4;
      }
    },
    activity: ({ name, remainingMs }) => setActivity(name, remainingMs),
    glance: ({ prop }) => propEffect(prop),
    beckon: ({ prop }) => propEffect(prop),
    prop: ({ name }) => propEffect(name),
    covered: ({ on }) => { covered = on === true; },
    pause: () => { paused = true; sync(); },
    resume: () => { paused = false; sync(); },
  };
  window.stage = { command(message) { if (Object.hasOwn(commands, message?.type)) commands[message.type](message); } };

  async function boot() {
    setFrame(Number(query.get('bottom') ?? 56));
    bgImg.src = 'deepsea-midnight-bg.webp';
    portraitImg.src = 'd-teacher-portrait-cutout.png';
    rimImg.src = 'd-teacher-rim.webp';
    tailImg.src = 'd-teacher-tail-fluid.webp';
    await Promise.all([bgImg.decode(), portraitImg.decode(), rimImg.decode(), tailImg.decode()]);
    sync();
    window.addEventListener('resize', () => {
      resizeStage();
      if (!moving()) {
        renderFrame(0, performance.now());
        scene.step(0, 0);
      }
    });
    document.addEventListener('visibilitychange', sync);
    media.addEventListener('change', sync);
    root.dataset.ready = '1';
    post({ type: 'ready' });
  }
  boot().catch(() => {
    root.dataset.ready = 'error';
    post({ type: 'error', message: 'comic assets' });
  });
})();
