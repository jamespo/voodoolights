// VoodooLights — p5.js (WEBGL) port of the Processing sketch.
// Glowing strands of coloured light swoop through 3D space, leaving long
// fading trails that blend additively where they cross, while the viewpoint
// flies freely around the scene through a starfield.
//
// Keys:
//   SPACE  new random pattern
//   m      toggle kaleidoscope mirroring
//   +/-    more / fewer strands
//   t      show the title again
//   f      toggle fullscreen
//   s      save a screenshot
//
// The look is built entirely from additive, depth-test-disabled geometry with
// per-vertex colours — no textures or custom shaders — so it is robust across
// browsers. Soft glow comes from stacking translucent bands and radial fans.

const TRAIL = 360;          // points kept per strand
let numStrands = 12;        // strands in the main cloud the camera flies through
const NUM_FAR = 28;         // extra strands looping far out, so there are always lights in view
let mirror = false;
let SHOW_TITLE = true;      // glowing title for the first few seconds
const TITLE = "Voodoo Lights (tribute)";
const TITLE_SECS = 10;
let titleStart = -1;
let titleSharp, titleGlow;
const MOTION_SPEED = 0.9;   // how fast the strands travel

let strands;
let lastMorph;

// Camera basis (world space), recomputed each frame; used for billboards.
let eye, camRight, camUp, prevEye = null, target, fwd, steer, smoothTarget;
let rollRate = 0;

const NUM_STARS = 1200;     // distant backdrop shell
const NUM_FLY = 1600;       // near stars we fly through
const FLY_BOX = 7000;       // side of the wrapping cube around the camera
let fly = [];
let travel;                 // accumulated flight offset
let flySpeed;
let stars = [];
let starSize = [], starPhase = [], starHue = [];

function setup() {
  createCanvas(windowWidth, windowHeight, WEBGL);
  frameRate(60);
  colorMode(HSB, 360, 100, 100, 100);
  setAttributes('antialias', true);
  noiseDetail(2, 0.35);

  eye = createVector();
  camRight = createVector();
  camUp = createVector(0, 1, 0);
  target = createVector();
  fwd = createVector();
  steer = createVector(0, 0, -1);
  smoothTarget = createVector();
  travel = createVector();

  makeTitle();
  makeStars();
  noCursor();
  reset();
}

function reset() {
  strands = new Array(numStrands + NUM_FAR);
  const baseHue = random(360);
  for (let i = 0; i < numStrands; i++) {
    strands[i] = new Strand(baseHue + i * (360.0 / numStrands) + random(-20, 20), createVector(), 1.0);
  }
  for (let i = 0; i < NUM_FAR; i++) {
    const home = p5.Vector.random3D().mult(random(2200, 3600));
    strands[numStrands + i] = new Strand(random(360), home, random(0.6, 0.9));
  }
  lastMorph = millis();
}

function draw() {
  background(0);
  blendMode(ADD);
  // Additive layering with no depth test: order doesn't matter, everything glows.
  drawingContext.disable(drawingContext.DEPTH_TEST);

  const t = millis() / 1000.0;

  // Every so often gently re-roll one strand so the pattern keeps evolving.
  if (millis() - lastMorph > 6000) {
    strands[floor(random(strands.length))].morph();
    lastMorph = millis();
  }

  for (const s of strands) s.update(t);

  updateCamera(t);
  drawStars(t);
  drawFlyingStars(t);

  const copies = mirror ? 4 : 1;
  for (let c = 0; c < copies; c++) {
    const sx = (c === 1 || c === 3) ? -1 : 1;
    const sy = (c >= 2) ? -1 : 1;
    for (const s of strands) s.render(mirror ? 0.55 : 1.0, sx, sy);
  }
  drawTitle();
}

// Flying camera: it always moves forward along its heading and steers smoothly
// towards a target — usually the head of one of the light strands, switching
// every few seconds — so it swoops through and around the lights, overshoots,
// loops back, and banks into its turns. It never reverses.
function wander(t, seed, range) {
  return (noise(t, seed) - 0.5) * 2.6 * range;
}

let chase = 0;
let nextChase = 0;
const CAM_SPEED = 4.35;     // world units per frame
const TURN_RATE = 0.0113;   // how quickly the heading follows the steering direction
const STEER_RATE = 0.0083;  // how quickly the steering direction follows the target
// Occasional cruise changes: every so often pick slower (-15%), normal or
// faster (+15%) and ease into it gradually.
let speedFactor = 1, speedGoal = 1, nextSpeedChange = 12;
let bank = 0;

function updateCamera(t) {
  if (prevEye === null) {            // first frame: start outside, facing in
    eye.set(0, -200, 2400);
    fwd.set(0, 0, -1);
    steer.set(0, 0, -1);
  }
  if (t > nextChase) {
    chase = floor(random(numStrands));   // only chase strands in the main cloud
    nextChase = t + random(7, 13);
  }
  const head = strands[chase].count > 0 ? strands[chase].at(0) : createVector();
  // Drift the target ahead/around the strand so we sweep past, not just tail it.
  target.set(head.x + wander(t * 0.1, 5, 250), head.y + wander(t * 0.1, 7, 250), head.z + wander(t * 0.1, 9, 250));
  // Pull back towards the middle if we've wandered too far out.
  if (eye.mag() > 2600) target.set(0, 0, 0);
  // Ease the target itself so switching strands never jerks the heading.
  if (prevEye === null) smoothTarget.set(target);
  smoothTarget.lerp(target, 0.0056);

  // Two-stage smoothing: the steering direction eases towards the target, and
  // the heading eases towards the steering direction, so the turn rate itself
  // ramps up and down gently instead of changing abruptly.
  const desired = p5.Vector.sub(smoothTarget, eye).normalize();
  steer = p5.Vector.lerp(steer, desired, STEER_RATE).normalize();
  const oldFwd = fwd.copy();
  fwd = p5.Vector.lerp(fwd, steer, TURN_RATE).normalize();

  if (t > nextSpeedChange) {
    const r = random(1);
    speedGoal = r < 0.3 ? 0.85 : (r < 0.6 ? 1.15 : 1.0);
    nextSpeedChange = t + random(10, 20);
  }
  speedFactor = lerp(speedFactor, speedGoal, 0.004);   // ~4s ease
  const speed = CAM_SPEED * speedFactor;
  eye.add(p5.Vector.mult(fwd, speed));

  // Stars stream past according to the camera's real motion.
  if (prevEye !== null) travel.add(p5.Vector.sub(eye, prevEye));
  prevEye = eye.copy();

  // Parallel-transport the up vector, then bank into turns plus a slow roll.
  camRight = fwd.cross(camUp).normalize();
  camUp = camRight.cross(fwd).normalize();
  const lateral = p5.Vector.sub(fwd, oldFwd).dot(camRight);
  bank = lerp(bank, lateral * 2.0, 0.03);
  rollRate = bank + 0.003 * (noise(t * 0.03, 91) - 0.5) * 2;
  const rr = p5.Vector.add(p5.Vector.mult(camRight, cos(rollRate)), p5.Vector.mult(camUp, sin(rollRate)));
  const uu = p5.Vector.sub(p5.Vector.mult(camUp, cos(rollRate)), p5.Vector.mult(camRight, sin(rollRate)));
  camRight = rr; camUp = uu;

  const look = p5.Vector.add(eye, fwd);
  perspective(PI / 2.8, width / height, 5, 30000);
  camera(eye.x, eye.y, eye.z, look.x, look.y, look.z, camUp.x, camUp.y, camUp.z);
}

function makeStars() {
  for (let i = 0; i < NUM_STARS; i++) {
    const v = p5.Vector.random3D().mult(random(3000, 9000));
    stars[i] = v;
    const r = random(1);
    starSize[i] = r < 0.7 ? 1.5 : (r < 0.94 ? 2.5 : 3.5);
    starPhase[i] = random(TWO_PI);
    starHue[i] = random(1) < 0.5 ? random(200, 240) : random(30, 60);
  }
  for (let i = 0; i < NUM_FLY; i++) {
    fly[i] = createVector(random(FLY_BOX), random(FLY_BOX), random(FLY_BOX));
  }
}

function wrapf(v) {
  v = v % FLY_BOX;
  return v < 0 ? v + FLY_BOX : v;
}

// Stars live in a cube that wraps around the camera; moving the cube's offset
// along the view direction makes them stream past like flying.
function drawFlyingStars(t) {
  flySpeed = 5.6 + 2.25 * sin(t * 0.06);
  travel.add(p5.Vector.mult(fwd, flySpeed - CAM_SPEED * 0.5));  // a little extra rush
  const half = FLY_BOX / 2;
  const streak = flySpeed * 5;

  strokeWeight(2);
  beginShape(LINES);
  for (let i = 0; i < NUM_FLY; i++) {
    // position relative to the camera, wrapped into [-half, half)
    const x = wrapf(fly[i].x - travel.x) - half;
    const y = wrapf(fly[i].y - travel.y) - half;
    const z = wrapf(fly[i].z - travel.z) - half;
    const d = sqrt(x * x + y * y + z * z);
    let a = constrain(1 - d / half, 0, 1);
    if (a <= 0) continue;
    a = a * a * 100;
    const h = (i % 2 === 0) ? 215 : 45;
    const wx = eye.x + x, wy = eye.y + y, wz = eye.z + z;
    stroke(h, 15, 100, a);
    vertex(wx, wy, wz);
    stroke(h, 15, 100, 0);
    vertex(wx + fwd.x * streak, wy + fwd.y * streak, wz + fwd.z * streak);
  }
  endShape();
}

function drawStars(t) {
  const sizes = [1.5, 2.5, 3.5];
  for (const sz of sizes) {
    strokeWeight(sz);
    beginShape(POINTS);
    for (let i = 0; i < NUM_STARS; i++) {
      if (starSize[i] !== sz) continue;
      const tw = 0.6 + 0.4 * sin(t * 1.7 + starPhase[i]);
      stroke(starHue[i], 20, 100, (sz === 1.5 ? 50 : 75) * tw);
      vertex(stars[i].x, stars[i].y, stars[i].z);
    }
    endShape();
  }
}

class Strand {
  constructor(h, home, scale) {
    this.pts = new Array(TRAIL);
    this.head = 0;
    this.count = 0;
    // Each axis blends two drifting sinusoids with Perlin noise, so paths swirl
    // but never settle into a repeating Lissajous figure.
    this.f1 = [0, 0, 0]; this.f2 = [0, 0, 0];
    this.p1 = [0, 0, 0]; this.p2 = [0, 0, 0];
    this.tf1 = [0, 0, 0]; this.tf2 = [0, 0, 0];
    this.axAmp = [0, 0, 0]; this.tAxAmp = [0, 0, 0]; this.seed = [0, 0, 0];
    this.noiseT = 0;

    this.home = home;           // centre of this strand's wandering
    this.scale = scale;         // overall size of its orbit
    this.widthMul = home.mag() > 0 ? 2.2 : 1.3;   // distant strands drawn fatter
    this.hue = (h + 360) % 360;
    this.randomise(true);
  }

  randomise(snap) {
    for (let a = 0; a < 3; a++) {
      this.tf1[a] = random(0.12, 0.4) * (random(1) < 0.5 ? -1 : 1);
      this.tf2[a] = random(0.25, 0.65) * (random(1) < 0.5 ? -1 : 1);
      this.tAxAmp[a] = random(550, 1000) * this.scale;
      if (snap) {
        this.f1[a] = this.tf1[a]; this.f2[a] = this.tf2[a];
        this.p1[a] = random(TWO_PI); this.p2[a] = random(TWO_PI);
        this.axAmp[a] = this.tAxAmp[a];
        this.seed[a] = random(1000);
      }
    }
    this.tSpeed = random(0.7, 1.4);
    if (snap) this.speed = this.tSpeed;
  }

  morph() { this.randomise(false); }

  update(t) {
    for (let a = 0; a < 3; a++) {
      this.f1[a] = lerp(this.f1[a], this.tf1[a], 0.002);
      this.f2[a] = lerp(this.f2[a], this.tf2[a], 0.002);
      this.axAmp[a] = lerp(this.axAmp[a], this.tAxAmp[a], 0.003);
    }
    this.speed = lerp(this.speed, this.tSpeed, 0.003);
    const step = MOTION_SPEED * this.speed / 60.0;
    this.noiseT += step * 0.05;
    const h = this.home.array();
    const c = [0, 0, 0];
    for (let a = 0; a < 3; a++) {
      // advance phases incrementally so frequency drift stays smooth
      this.p1[a] += this.f1[a] * step;
      this.p2[a] += this.f2[a] * step;
      const wave = 0.65 * sin(this.p1[a]) + 0.35 * sin(this.p2[a]);
      // very slow noise only drifts the centre of the strand's orbit
      const drift = (noise(this.seed[a], this.noiseT) - 0.5) * 1300 * this.scale;
      c[a] = h[a] + this.axAmp[a] * wave + drift;
    }
    this.pts[this.head] = createVector(c[0], c[1], c[2]);
    this.head = (this.head + 1) % TRAIL;
    if (this.count < TRAIL) this.count++;
    this.hue = (this.hue + 0.08) % 360;
  }

  at(i) { // i = 0 newest ... count-1 oldest
    return this.pts[(this.head - 1 - i + TRAIL * 2) % TRAIL];
  }

  render(intensity, sx, sy) {
    if (this.count < 3) return;
    // Stacked bands with falling alpha fake a soft cross-section: wide coloured
    // halo, mid glow, and a thin white-hot core.
    this.ribbon(sx, sy, 70 * this.widthMul, 100, 30 * intensity);
    this.ribbon(sx, sy, 22 * this.widthMul, 90, 65 * intensity);
    this.ribbon(sx, sy, 6 * this.widthMul, 15, 100 * intensity);
    // Bright flare at the head.
    const p = this.at(0);
    const cx = sx * p.x, cy = sy * p.y, cz = p.z;
    glowBlob(cx, cy, cz, 70 * this.widthMul, this.hue, 80, 100, 80 * intensity);
    glowBlob(cx, cy, cz, 16 * this.widthMul, 0, 0, 100, 100 * intensity);
  }

  ribbon(sx, sy, halfW, sat, alpha) {
    noStroke();
    beginShape(TRIANGLE_STRIP);
    let prevN = null;
    for (let i = 0; i < this.count; i++) {
      const p = this.at(i);
      // tangent over a wide window so tiny steps don't make it jitter
      const a = this.at(max(0, i - 4)), b = this.at(min(this.count - 1, i + 4));
      const pos = createVector(sx * p.x, sy * p.y, p.z);
      const tan = createVector(sx * (a.x - b.x), sy * (a.y - b.y), a.z - b.z);
      const view = p5.Vector.sub(eye, pos);
      let n = tan.cross(view);
      const m = n.mag();
      // when the strand points straight at the camera the side vector is
      // ill-defined: reuse the previous one instead.
      // sine of the angle between the strand and the line of sight
      const sinA = m / max(1e-6, tan.mag() * view.mag());
      if (sinA < 1e-3) {
        if (prevN === null) continue;
        n = prevN.copy();
      } else {
        n.div(m);
        if (prevN !== null) {
          if (n.dot(prevN) < 0) n.mult(-1);
          n = p5.Vector.lerp(prevN, n, 0.5).normalize();
        }
      }
      prevN = n.copy();
      const k = 1.0 - i / (this.count - 1);        // 1 at head, 0 at tail
      n.mult(halfW * (0.35 + 0.65 * k));           // taper towards the tail
      const h = (this.hue - i * 0.8 + 360) % 360;
      // fade where the strand points at the camera, where a flat ribbon would
      // fan out into spikes
      const edgeOn = constrain(sinA * 4, 0, 1);
      fill(h, sat, 100, alpha * pow(k, 1.4) * edgeOn);
      vertex(pos.x - n.x, pos.y - n.y, pos.z - n.z);
      vertex(pos.x + n.x, pos.y + n.y, pos.z + n.z);
    }
    endShape();
  }
}

// Camera-facing radial fan: bright at the centre, fading to transparent at the
// rim — a soft round glow, the per-vertex-colour stand-in for a glow sprite.
const GLOW_SEG = 14;
function glowBlob(cx, cy, cz, r, h, s, b, aCenter) {
  const rx = camRight.x, ry = camRight.y, rz = camRight.z;
  const ux = camUp.x, uy = camUp.y, uz = camUp.z;
  noStroke();
  beginShape(TRIANGLE_FAN);
  fill(h, s, b, aCenter);
  vertex(cx, cy, cz);
  fill(h, s, b, 0);
  for (let i = 0; i <= GLOW_SEG; i++) {
    const ang = (i / GLOW_SEG) * TWO_PI;
    const c = cos(ang) * r, sn = sin(ang) * r;
    vertex(cx + rx * c + ux * sn, cy + ry * c + uy * sn, cz + rz * c + uz * sn);
  }
  endShape();
}

function keyPressed() {
  document.body.classList.add('started');
  if (key === ' ') reset();
  else if (key === 'm' || key === 'M') mirror = !mirror;
  else if (key === '+' || key === '=') { numStrands = min(16, numStrands + 1); reset(); }
  else if (key === '-' || key === '_') { numStrands = max(1, numStrands - 1); reset(); }
  else if (key === 's' || key === 'S') saveCanvas('voodoo', 'png');
  else if (key === 't' || key === 'T') titleStart = millis();
  else if (key === 'f' || key === 'F') { if (fullscreen()) fullscreen(false); else fullscreen(true); }
}

function windowResized() {
  resizeCanvas(windowWidth, windowHeight);
  makeTitle();
}

// ---- Title -------------------------------------------------------------
// Pre-rendered once into 2D buffers: a crisp text layer plus a heavily
// shadow-blurred copy used as a soft halo. Both are drawn additively over the
// scene in screen space.
function makeTitle() {
  const w = width, h = max(1, floor(height / 4));
  const ts = 96 * (width / 1920);
  const fontStack = 'Futura, "Avenir Next", "Century Gothic", Helvetica, Arial, sans-serif';

  titleSharp = createGraphics(w, h);
  titleSharp.clear();
  titleSharp.textAlign(CENTER, CENTER);
  titleSharp.textFont(fontStack);
  titleSharp.textSize(ts);
  titleSharp.noStroke();
  titleSharp.fill(255);
  titleSharp.text(TITLE, w / 2, h / 2);

  titleGlow = createGraphics(w, h);
  titleGlow.clear();
  titleGlow.textAlign(CENTER, CENTER);
  titleGlow.textFont(fontStack);
  titleGlow.textSize(ts);
  titleGlow.noStroke();
  titleGlow.fill(255);
  titleGlow.drawingContext.shadowColor = 'rgba(255,255,255,1)';
  titleGlow.drawingContext.shadowBlur = ts * 0.7;
  // Stack several passes so the bloom builds up and spreads.
  for (let i = 0; i < 4; i++) titleGlow.text(TITLE, w / 2, h / 2);
}

function drawTitle() {
  if (!SHOW_TITLE) return;
  if (titleStart < 0) titleStart = millis();
  const e = (millis() - titleStart) / 1000.0;
  if (e > TITLE_SECS) return;
  // fade in over 2s, hold, fade out over the last 3s
  let a = min(constrain(e / 2.0, 0, 1), constrain((TITLE_SECS - e) / 3.0, 0, 1));
  a = a * a * (3 - 2 * a);
  const pulse = 0.85 + 0.15 * sin(e * 2.5);
  const h = (e * 25 + 280) % 360;
  const hh = height / 4.0;

  push();
  camera();        // reset to the default view for a screen-space overlay
  perspective();
  imageMode(CENTER);
  tint(h, 90, 100, 100 * a * pulse);
  image(titleGlow, 0, 0, width, hh);
  image(titleGlow, 0, 0, width, hh);
  tint((h + 30) % 360, 75, 100, 90 * a * pulse);
  image(titleGlow, 0, 0, width, hh);
  tint(h, 20, 100, 95 * a);
  image(titleSharp, 0, 0, width, hh);
  noTint();
  pop();
}
