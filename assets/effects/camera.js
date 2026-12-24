(() => {
  'use strict';
  const base = new URL('.', document.currentScript.src);
  const streams = new WeakMap();

  async function loadImage(src) {
    const image = new Image();
    image.src = src;
    await image.decode();
    return image;
  }
  async function prepare(value) {
    const config = JSON.parse(value);
    const background = config.background ? await loadImage(config.background) : null;
    const triggers = [], manual = config.stickers.find(s => s.id === config.manual);
    for (const item of config.stickers) {
      if (config.auto && item.trigger) triggers.push(item);
      else if (manual !== item) continue;
      item.image = await loadImage(item.src);
    }
    const filter = config.filter ? (await import('./filters.mjs')).videoFilter(config.filter,
      config.filter.art ? await loadImage(config.filter.art) : null) : null;
    return {background, manual, triggers, filter};
  }

  function features(p, hands, aspect) {
    if (!p || [0, 11, 12].some(i => p[i].visibility < .5)) return null;
    const cx = (p[11].x + p[12].x) / 2, cy = (p[11].y + p[12].y) / 2;
    const span = Math.hypot(p[11].x - p[12].x, (p[11].y - p[12].y) * aspect);
    if (span < .06) return null;
    const vector = [];
    for (const i of [0, 13, 14, 15, 16]) {
      if (p[i].visibility < .45) vector.push(0, 0);
      else vector.push((p[i].x - cx) / span, (p[i].y - cy) * aspect / span);
    }
    for (const h of hands.sort((a, b) => a[0].x - b[0].x)) {
      vector.push((h[0].x - cx) / span, (h[0].y - cy) * aspect / span);
      const palm = Math.max(.01, Math.hypot(h[9].x - h[0].x, (h[9].y - h[0].y) * aspect));
      for (const i of [4, 8, 12, 16, 20])
        vector.push((h[i].x - h[0].x) / palm, (h[i].y - h[0].y) * aspect / palm);
    }
    return vector;
  }

  function match(triggers, result) {
    let best, limit = .19 * .19;
    for (const label of result.expressions || []) {
      const item = triggers.find(s => s.trigger === label);
      if (item) return item;
    }
    const vector = result.vector;
    if (vector) for (const sticker of triggers) {
      if (sticker.trigger !== 'custom') continue;
      for (const sample of sticker.samples) {
        if (sample.length !== vector.length) continue;
        let sum = 0, used = 0;
        for (let i = 0; i < sample.length; i += 2) {
          if (i >= 2 && i < 10 && ((!sample[i] && !sample[i+1]) || (!vector[i] && !vector[i+1]))) continue;
          sum += (sample[i] - vector[i]) ** 2 + (sample[i+1] - vector[i+1]) ** 2;
          used += 2;
        }
        if (used < 6) continue;
        const distance = sum / used;
        if (distance < limit) { best = sticker; limit = distance; }
      }
    }
    if (best) return best;
    for (const label of result.labels) {
      const item = triggers.find(s => s.trigger === label);
      if (item) return item;
    }
  }

  function overlay(ctx, sticker, points) {
    if (!points || points[2].visibility < .5 || points[5].visibility < .5) return;
    const [left, right] = [points[2], points[5]].sort((a, b) => a.x - b.x);
    const {width, height} = ctx.canvas;
    const dx = (right.x - left.x) * width, dy = (right.y - left.y) * height;
    const eyes = Math.hypot(dx, dy);
    if (eyes < 3) return;
    const w = eyes * 3.2 * sticker.scale, h = w * sticker.image.height / sticker.image.width;
    const offset = eyes * (sticker.anchor === 'top' ? -1.65 : sticker.anchor === 'face' ? .55 : 0);
    ctx.save();
    ctx.translate((left.x + right.x) * width / 2, (left.y + right.y) * height / 2);
    ctx.rotate(Math.atan2(dy, dx));
    ctx.drawImage(sticker.image, -w / 2, offset - h / 2, w, h);
    ctx.restore();
  }

  function createWorker() {
    return new Worker(new URL('vision-worker.js', base));
  }
  function detect(worker, image, task, background, timestamp, transfer) {
    return new Promise((resolve, reject) => {
      worker.onmessage = ({data}) => data.error ? reject(new Error(data.error)) : resolve(data);
      worker.onerror = event => reject(new Error(event.message || 'Không tải được MediaPipe.'));
      worker.postMessage({image, hands:task === 'hands', facial:task === 'face', background, timestamp},
        transfer ? [image] : []);
    });
  }

  // Only start the tasks selected for this frame. Transfer ownership to the last worker.
  function detectors() {
    const workers = {};
    return {
      async infer(image, hands, background, timestamp, face = false, pose = true) {
        const tasks = [hands && 'hands', face && 'face', pose && 'pose'].filter(Boolean);
        for (const key of Object.keys(workers)) {
          if (!tasks.includes(key)) {
            workers[key].terminate();
            delete workers[key];
          }
        }
        const data = {};
        await Promise.all(tasks.map(async (task, i) => {
          workers[task] ??= createWorker();
          data[task] = await detect(workers[task], image, task, background, timestamp, i === tasks.length - 1);
        }));
        const body = data.pose, facial = data.face?.face;
        const vector = body ? features(body.points, data.hands?.hands || [], body.height / body.width) : null;
        const points = facial ? {2:facial.left, 5:facial.right} : body?.points;
        return {...body, points, labels:data.hands?.labels || [], expressions:data.face?.labels, face:facial, vector};
      },
      terminate() { for (const worker of Object.values(workers)) worker.terminate(); }
    };
  }

  async function camera(raw, preview = null) {
    const video = document.createElement('video');
    video.playsInline = video.muted = true;
    video.srcObject = raw;
    await video.play();
    const canvas = document.createElement('canvas'), ctx = canvas.getContext('2d', {willReadFrequently:true});
    const mask = document.createElement('canvas'), alpha = mask.getContext('2d');
    canvas.width = video.videoWidth;
    canvas.height = video.videoHeight;
    const stream = canvas.captureStream(30);
    const track = stream.getVideoTracks()[0];
    let worker, latest, previous, pending, current, busy = false, closed = false, retry = 0;
    let captured = 0, submitted = 0, lastVideoTime = -1, failures = 0;

    async function analyze(config, permitted, timestamp, face, pose) {
      busy = true;
      const before = current;
      try {
        worker ??= detectors();
        const width = Math.min(480, canvas.width);
        const image = await createImageBitmap(video, {resizeWidth:width,
          resizeHeight:Math.round(width * canvas.height / canvas.width)});
        if (closed) { image.close(); return; }
        const hands = permitted && config.triggers.some(s => !s.trigger.startsWith('Face_'));
        const data = await worker.infer(image, hands, !!config.background, timestamp, face, pose);
        if (closed || config !== previous) return;
        failures = 0;
        const item = permitted && match(config.triggers, data);
        if (!latest || timestamp - latest.timestamp > 350) current = pending = null;
        current = item && item === pending ? item : null;
        pending = item;
        if (data.mask) {
          mask.width = data.width;
          mask.height = data.height;
          const pixels = alpha.createImageData(mask.width, mask.height);
          for (let i = 0; i < data.mask.length; i++)
            pixels.data[i * 4 + 3] = Math.max(0, Math.min(255, (data.mask[i] - .35) * 850));
          alpha.putImageData(pixels, 0, 0);
        }
        latest = {timestamp, points:data.points, face:data.face, masked:!!data.mask};
      } catch (error) {
        if (closed) return;
        
        failures++;
        retry = performance.now() + (failures === 1 ? 250 : 5000);
        worker?.terminate();
        worker = null;
        latest = current = pending = null;
        if (failures === 2)
          preview.error('Không tải được bộ nhận diện. Hãy kiểm tra mô hình MediaPipe.');
      } finally {
        busy = false;
        if (!closed) draw(before !== current);
      }
    }

    function draw(immediate = false) {
      if (closed) return;
      const config = preview.settings;
      const permitted = preview.allowed;
      const time = performance.now();
      if (previous !== config) {
        previous = config;
        latest = current = pending = null;
        failures = retry = 0;
      }
      const stickers = permitted && config && (config.manual || config.triggers.length);
      const face = !!(config?.filter?.needsFace || (stickers && config.triggers.some(s => s.trigger.startsWith('Face_'))));
      const pose = !!(config?.background || (stickers && (!face || config.triggers.some(s => s.trigger === 'custom'))));
      const active = face || pose;
      if (!active && !busy && worker) {
        worker.terminate();
        worker = latest = current = pending = null;
      }
      if (active && !busy && time >= retry && captured !== submitted) {
        submitted = captured;
        analyze(config, permitted, captured, face, pose);
      }
      const fresh = active && latest && time - latest.timestamp <= 350;
      const w = canvas.width, h = canvas.height;
      if (config?.background) {
        if (fresh && latest.masked) {
          ctx.drawImage(video, 0, 0, w, h);
          ctx.globalCompositeOperation = 'destination-in';
          ctx.drawImage(mask, 0, 0, w, h);
          ctx.globalCompositeOperation = 'destination-over';
        }
        ctx.drawImage(config.background, 0, 0, w, h);
        ctx.globalCompositeOperation = 'source-over';
      } else ctx.drawImage(video, 0, 0, w, h);
      config?.filter?.render(ctx, fresh && latest.face);
      if (fresh && permitted && (current || config.manual))
        overlay(ctx, current || config.manual, latest.points);
      // Publish a confirmed change without waiting for the next 30 fps capture tick.
      if (immediate) track.requestFrame?.();
    }
    function tick() {
      if (closed) return;
      if (video.currentTime !== lastVideoTime) {
        if (video.videoWidth && video.videoHeight &&
            (canvas.width !== video.videoWidth || canvas.height !== video.videoHeight)) {
          canvas.width = video.videoWidth;
          canvas.height = video.videoHeight;
          latest = null;
        }
        lastVideoTime = video.currentTime;
        captured = performance.now();
        draw();
      }
      if (video.requestVideoFrameCallback) video.requestVideoFrameCallback(tick);
      else requestAnimationFrame(tick);
    }
    streams.set(stream, () => {
      closed = true;
      worker?.terminate();
      video.srcObject = null;
      for (const track of [...raw.getTracks(), ...stream.getTracks()]) track.stop();
      streams.delete(stream);
    });
    raw.getVideoTracks()[0].onended = () => {
      stream.getVideoTracks()[0].dispatchEvent(new Event('ended'));
      stop(stream);
    };
    tick();
    return stream;
  }

  function stop(stream) { streams.get(stream)?.(); }
function artwork(symbol, legacy = false) {
  const canvas = document.createElement('canvas');
  canvas.width = 320;
  canvas.height = 160;
  const c = canvas.getContext('2d');
  c.lineWidth = 9;
  c.lineJoin = 'round';
  if (symbol === 'glasses') {
    c.strokeStyle = '#151c35';
    c.fillStyle = '#192345';
    c.beginPath(); c.moveTo(5, 50); c.lineTo(315, 50); c.stroke();
    for (const x of [85, 235]) {
      if (legacy) {
        c.beginPath(); c.ellipse(x, 81, 65, 48, 0, 0, Math.PI * 2); c.fill();
      } else {
        c.save(); c.translate(x, 81); c.scale(65, 48);
        c.beginPath(); c.arc(0, 0, 1, 0, Math.PI * 2); c.fill(); c.restore();
      }
      c.fillStyle = '#79dcff';
      c.beginPath(); c.moveTo(x - 40, 78); c.lineTo(x - 19, 53); c.lineTo(x + 4, 53);
      c.lineTo(x - 17, 78); c.fill(); c.fillStyle = '#192345';
    }
  } else if (symbol === 'crown') {
    c.fillStyle = '#ffcc36'; c.strokeStyle = '#ec8714';
    c.beginPath(); c.moveTo(43, 141); c.lineTo(14, 22); c.lineTo(103, 85);
    c.lineTo(160, 10); c.lineTo(217, 85); c.lineTo(306, 22); c.lineTo(277, 141);
    c.closePath(); c.fill(); c.stroke();
    c.fillStyle = '#e83a72'; c.beginPath(); c.arc(160, 97, 22, 0, 2 * Math.PI); c.fill();
  } else {
    c.fillStyle = '#f33967'; c.strokeStyle = '#fff';
    for (const x of [78, 242]) {
      c.beginPath(); c.moveTo(x, 143);
      c.bezierCurveTo(x - 148, 37, x - 37, -18, x, 43);
      c.bezierCurveTo(x + 37, -18, x + 148, 37, x, 143); c.stroke(); c.fill();
    }
  }
  return canvas.toDataURL();
}
function drawBackground(scene, photo, ctx) {
  ctx.fillStyle = scene.color;
  ctx.fillRect(0, 0, 1280, 720);
  if (photo) {
    const k = Math.max(1280 / photo.width, 720 / photo.height) * scene.zoom;
    ctx.drawImage(photo, scene.x - photo.width * k / 2, scene.y - photo.height * k / 2,
      photo.width * k, photo.height * k);
  }
  ctx.fillStyle = scene.ink;
  ctx.font = 'bold ' + scene.size + 'px sans-serif';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillText(scene.text, scene.tx, scene.ty);
}
function accessoryArt(type) {
  if (!type) return '';
  const canvas = document.createElement('canvas');
  canvas.width = 512;
  canvas.height = 256;
  const c = canvas.getContext('2d');
  function oval(x,y,rx,ry,color) {
    c.fillStyle = color;
    c.beginPath();
    c.ellipse(x,y,rx,ry,0,0,Math.PI*2);
    c.fill();
  }
  if (type === 'cat') {
    for (let i = 0; i < 2; i++) {
      c.fillStyle = '#392e56';
      c.beginPath(); c.moveTo(15,228); c.quadraticCurveTo(10,-18,47,14);
      c.lineTo(215,160); c.closePath(); c.fill();
      c.fillStyle = '#ff92ac';
      c.beginPath(); c.moveTo(44,188); c.lineTo(49,58); c.lineTo(167,147); c.fill();
      c.translate(512,0); c.scale(-1,1);
    }
  } else if (type === 'pup') {
    for (const x of [151,361]) {
      oval(x,160,120,88,'#ffdbad');
      for (const d of [-35,0,35]) oval(x+d,155+Math.abs(d),9,9,'#965137');
    }
    oval(256,85,107,74,'#392b3a'); oval(231,53,37,15,'#937386');
  } else {
    for (const x of [159,353]) oval(x,128,148,97,'#342564');
    for (const x of [159,353]) {
      for (let i = 0; i < 16; i++)
        oval(x+Math.cos(i*Math.PI/8)*117,128+Math.sin(i*Math.PI/8)*74,8,8,'#ffda71');
      c.globalCompositeOperation = 'destination-out';
      oval(x,128,74,43,'black');
      c.globalCompositeOperation = 'source-over';
    }
  }
  return canvas.toDataURL();
}

  // Adapted from web_client/web/effects/{camera,studio,studio.filters}.js.
  async function recipe({FILTER:f, BACKGROUND:b, STICKER:s, amount, auto}) {
    let background = '';
    if (b) {
      const canvas = document.createElement('canvas');
      canvas.width=1280; canvas.height=720;
      drawBackground({color:'#29494a',ink:'#fff',text:'',size:58,zoom:1,x:640,y:360,tx:640,ty:105,
        ...b.options}, b.src ? await loadImage(b.src) : null, canvas.getContext('2d'));
      background = canvas.toDataURL('image/jpeg',.91);
    }
    const filter = f && amount ? {brightness:0,contrast:0,saturation:0,warmth:0,smooth:0,
      glow:0,eyes:0,mouth:0,cheeks:0,head:0,stretch:0,twist:0,...f.options,amount,
      art:accessoryArt(f.options.accessory)} : null;
    const stickers = s ? [{anchor:'eyes',scale:1,trigger:'',samples:[], ...s.options,
      id:s.id,src:s.src || artwork(s.options.art)}] : [];
    return prepare(JSON.stringify({background,filter,stickers,auto,manual:auto ? null : s?.id}));
  }
  window.effects = {camera,stop,recipe};
})();
