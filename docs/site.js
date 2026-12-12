const $ = selector => document.querySelector(selector);
// Wait for the transparent stage to decode before showing the simulated overlay.
const device = $('.device');
device.style.visibility = 'hidden';
$('.hardware').decode().catch(() => {}).finally(() => { device.style.visibility = 'visible'; });
const reduced = matchMedia('(prefers-reduced-motion: reduce)');
// The pupil leads each move. Hold the last position for the reading sequence.
const stops = [
  [0,.50,.18], [1,.07,.86], [3,.94,.08], [5,.15,.64],
  [6.6,.56,.86], [8.1,.96,.65], [9.6,.08,.08], [11,.50,.48],
  [19,.50,.18]
];
const clamp = n => Math.min(1,Math.max(0,n));
function gazeAt(time,response) {
  const i = stops.findLastIndex(([start]) => start <= time);
  const [start,x,y] = stops[i];
  const [,prevX,prevY] = stops[Math.max(0,i-1)];
  const t = 2*Math.PI*(time-start)/response;
  const remaining = (1+t)*Math.exp(-t);
  return [x+(prevX-x)*remaining,y+(prevY-y)*remaining];
}

function createGaze() {
  const screen = $('.screen');
  const panel = $('.prompt');
  const eye = $('.gaze');
  const lid = $('.eyelid');
  const pupil = $('.pupil');
  let width, height, panelWidth, panelHeight;
  let focus = [.5,.18], target = focus, x = .5, y = .18, scale = .7;
  let manual = false, idle, delay, drag;
  let refresh;
  function measure() {
    width = screen.clientWidth;
    height = screen.clientHeight;
    panelWidth = panel.offsetWidth;
    panelHeight = panel.offsetHeight;
    refresh?.();
  }
  new ResizeObserver(measure).observe(screen);
  measure();

  function render(time,dt,paused) {
    const auto = !manual && !paused;
    const reading = time > 11.55 && time < 19;
    if (auto) {
      focus = gazeAt(time,.23);
      target = gazeAt(Math.max(0,time-.21),.49);
    }
    const grow = clamp(Math.min(time-11.55,19-time)*1.8);
    const travelScale = panelWidth > width*.6 ? .84 : .77;
    const desired = travelScale+(1-travelScale)*grow;
    const easing = paused ? Number(manual) : 1-Math.exp(-dt*16);
    x += (target[0]-x)*easing;
    y += (target[1]-y)*easing;
    scale += (desired-scale)*easing;
    const dx = (x-.5)*(width*.94-panelWidth*scale);
    const dy = (y-.5)*(height*.87-panelHeight*scale)+height*.018;
    panel.style.transform = `translate(-50%,-50%) translate3d(${dx}px,${dy}px,0) scale(${scale})`;
    // Small movements during reading stay within the panel.
    const scan = !manual && reading ? ((time-11.55)%2.5/2.5-.5)*.22 : 0;
    pupil.style.transform = `translate(${-50+(focus[0]+scan-.5)*112}%,${-50+(focus[1]-.5)*60}%)`;
    const blink = Math.min(Math.abs(time-4.6),Math.abs(time-10.72),Math.abs(time-17.15));
    lid.style.transform = 'scaleY('+(manual ? 1 : .08+.92*clamp(blink/.10))+')';
    return clamp((time-11.55)/7.5)*3;
  }

  function guide(u,v) {
    manual = true;
    focus = [clamp(u),clamp(v)];
    clearTimeout(delay);
    clearTimeout(idle);
    const settle = () => {
      const r = panel.getBoundingClientRect();
      const s = screen.getBoundingClientRect();
      const px = s.left+focus[0]*s.width, py = s.top+focus[1]*s.height;
      if (px<r.left || px>r.right || py<r.top || py>r.bottom) target = focus;
      refresh();
    };
    if (reduced.matches) settle();
    else delay = setTimeout(settle,105);
    idle = setTimeout(() => { manual = false; },3000);
    refresh();
  }
  function point(event) {
    const r = screen.getBoundingClientRect();
    guide((event.clientX-r.left)/r.width,(event.clientY-r.top)/r.height);
  }
  screen.addEventListener('pointerdown',point);
  screen.addEventListener('pointermove',point);
  eye.addEventListener('pointerdown',event => {
    drag = event.pointerId;
    eye.setPointerCapture(drag);
  });
  eye.addEventListener('pointermove',event => {
    if (event.pointerId !== drag) return;
    const r = eye.getBoundingClientRect();
    if (event.clientX > r.right+10) point(event);
    else guide((event.clientX-r.left)/r.width,(event.clientY-r.top)/r.height);
  });
  eye.addEventListener('lostpointercapture',() => { drag = null; });
  screen.addEventListener('keydown',event => {
    const arrows = {ArrowLeft:[-1,0],ArrowRight:[1,0],ArrowUp:[0,-1],ArrowDown:[0,1]};
    if (arrows[event.key]) {
      event.preventDefault();
      const [dx,dy] = arrows[event.key];
      guide(focus[0]+dx*.25,focus[1]+dy*.25);
    } else if (event.key === ' ') {
      event.preventDefault();
      $('#toggle').click();
    }
  });
  return {render, onChange(fn) {refresh=fn;}};
}

const script = [
  'The best way to tell a story',
  'is to speak like you’re talking',
  'to just one person.',
  'Imagine a friend on the other',
  'side of the lens. What would',
  'you want them to remember?',
  'Start there. Take a breath.',
  'Let the words come naturally.'
];

// One extra row enters the viewport during each line change.
function createReader(root, toggle, gaze) {
  const lines = root.querySelector('.lines');
  const text = gaze ? script.slice(0,3) : script;
  const wave = root.querySelector('.wave');
  [35,62,95,50,76,38,92,65,30].forEach((height,i) => {
    const bar = document.createElement('i');
    bar.style.height = height + '%';
    bar.style.animationDelay = -i * .23 + 's';
    wave.append(bar);
  });
  lines.replaceChildren();
  const rows = Array.from({length:4}, () => lines.appendChild(document.createElement('div')));
  let mode = 0, elapsed = 0, current = -1, paused = reduced.matches, visible = false;
  let frame, previous, waiting = false;
  const time = root.querySelector('.time');
  const status = root.querySelector('#state');

  function setLabel(element, value) {
    if (element.textContent !== value) element.textContent = value;
  }
  function render(dt = 0) {
    // Give the simulated speaker a breath every two lines in voice mode.
    const phase = elapsed % 7;
    waiting = mode === 1 && phase >= 5;
    const position = gaze ? gaze.render(elapsed,dt,paused) : mode === 1 ? 2 * Math.floor(elapsed / 7) + Math.min(phase,5) / 2.5 : elapsed / 3;
    const line = Math.floor(position);
    const fraction = position - line;
    if (line !== current) {
      rows.forEach((row,i) => {
        row.replaceChildren();
        text[(line+i) % text.length].split(' ').forEach(word => {
          const span = document.createElement('span');
          span.textContent = word;
          row.append(span, ' ');
        });
      });
      current = line;
    }
    const scroll = mode ? fraction : Math.max(0, (fraction-.86)/.14);
    const shift = mode ? scroll : scroll*scroll*(3-2*scroll);
    lines.style.transform = 'translateY(' + (-25*shift) + '%)';
    rows.forEach((row,i) => {
      row.classList.toggle('current',i === Math.round(shift));
      if (i) return;
      Array.from(row.children).forEach((word,j) => {
        word.classList.toggle('spoken', !mode && j < Math.ceil(fraction*row.children.length/.86));
      });
    });
    if (time) setLabel(time, '00:' + String(Math.floor(position*2.5)).padStart(2,'0'));
    if (status) setLabel(status, paused ? 'Paused' : ['Word tracking', waiting ? 'Waiting for speech' : 'Speaking', 'Steady pace'][mode]);
    root.classList.toggle('still', paused || waiting || !visible || mode === 2 || (gaze && !position));
  }
  function tick(now) {
    const dt = Math.max(0,Math.min((now - previous) / 1000, .1));
    elapsed += dt;
    elapsed %= gaze ? 20 : mode === 1 ? 28 : script.length * 3;
    previous = now;
    render(dt);
    frame = requestAnimationFrame(tick);
  }
  function update() {
    cancelAnimationFrame(frame);
    toggle.setAttribute('aria-label', (paused ? 'Play ' : 'Pause ') + (time ? 'preview' : 'example'));
    toggle.querySelector('use').setAttribute('href',paused ? '#play' : '#pause');
    render();
    if (visible && !paused) {
      previous = performance.now();
      frame = requestAnimationFrame(tick);
    }
  }
  gaze?.onChange(() => { if (paused) render(); });
  new IntersectionObserver(([entry]) => { visible = entry.isIntersecting; update(); }).observe(gaze ? root.parentElement : root);
  toggle.onclick = () => { paused = !paused; update(); };
  reduced.addEventListener('change', () => { paused = reduced.matches; update(); });
  update();
  return { update, select(index) { mode = index; elapsed = 0; paused = reduced.matches; update(); } };
}
createReader($('.prompt'), $('#toggle'), createGaze());
const example = createReader($('.sample'), $('#sampleToggle'));
const modes = document.querySelectorAll('.modes button');
modes.forEach((button,index) => {
  button.onclick = () => {
    modes.forEach(item => item.setAttribute('aria-pressed',item === button));
    example.select(index);
  };
});

const menu = $('.menu');
function setMenu(open) {
  menu.setAttribute('aria-expanded',open);
  $('#nav').classList.toggle('open',open);
}
menu.onclick = () => setMenu(menu.getAttribute('aria-expanded') === 'false');
document.addEventListener('click',event => { if (!menu.contains(event.target)) setMenu(false); });
document.addEventListener('keydown',event => { if (event.key === 'Escape') setMenu(false); });
