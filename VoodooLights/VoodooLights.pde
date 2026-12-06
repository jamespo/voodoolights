// VoodooLights — a homage to the classic "Voodoo Lights" screensaver.
// Glowing strands of coloured light swoop through 3D space, leaving
// long fading trails that blend additively where they cross, while the
// viewpoint flies freely around the scene through a starfield.
//
// Keys:
//   SPACE  new random pattern
//   m      toggle kaleidoscope mirroring
//   +/-    more / fewer strands
//   t      show the title again
//   s      save a screenshot
//   ESC    quit

final int TRAIL = 420;          // points kept per strand
int numStrands = 14;              // strands in the main cloud the camera flies through
final int NUM_FAR = 36;           // extra strands looping far out, so there are always lights in view
boolean mirror = false;
boolean SHOW_TITLE = true;        // glowing title for the first few seconds
final String TITLE = "Voodoo Lights (tribute)";
final float TITLE_SECS = 10;
float titleStart = -1;
PGraphics titleSharp, titleHalo, titleHaloWide;
final float MOTION_SPEED = 0.9;   // how fast the strands travel

Strand[] strands;
PImage glow;                 // soft glow sprite
PImage ribbonTex;            // soft cross-section profile for the light ribbons
float lastMorph;

// Camera basis (world space), recomputed each frame; used for billboards.
PVector eye = new PVector(), camRight = new PVector(), camUp = new PVector(0, 1, 0);
PVector prevEye = null, target = new PVector();
float rollRate = 0;

final int NUM_STARS = 1200;        // distant backdrop shell
final int NUM_FLY = 1600;          // near stars we fly through
final float FLY_BOX = 7000;        // side of the wrapping cube around the camera
PVector[] fly = new PVector[NUM_FLY];
PVector travel = new PVector();    // accumulated flight offset
PVector fwd = new PVector();
float flySpeed;
PVector[] stars = new PVector[NUM_STARS];
float[] starSize = new float[NUM_STARS], starPhase = new float[NUM_STARS], starHue = new float[NUM_STARS];

void settings() {
  fullScreen(P3D);
  smooth(8);
}

void setup() {
  frameRate(60);
  colorMode(HSB, 360, 100, 100, 100);
  glow = makeGlowSprite(64);
  ribbonTex = makeRibbonTexture(128);
  noiseDetail(2, 0.35);
  makeTitle();
  makeStars();
  noCursor();
  reset();
}

void reset() {
  strands = new Strand[numStrands + NUM_FAR];
  float baseHue = random(360);
  for (int i = 0; i < numStrands; i++) {
    strands[i] = new Strand(baseHue + i * (360.0 / numStrands) + random(-20, 20), new PVector(), 1.0);
  }
  for (int i = 0; i < NUM_FAR; i++) {
    PVector home = PVector.random3D().mult(random(2200, 3600));
    strands[numStrands + i] = new Strand(random(360), home, random(0.6, 0.9));
  }
  lastMorph = millis();
}

void draw() {
  background(0);
  blendMode(ADD);
  hint(DISABLE_DEPTH_TEST);

  float t = millis() / 1000.0;

  // Every ~25s gently re-roll the motion so the pattern keeps evolving.
  if (millis() - lastMorph > 6000) {
    strands[(int) random(strands.length)].morph();   // one strand at a time
    lastMorph = millis();
  }

  for (Strand s : strands) s.update(t);
  // Debug: VOODOO_SNAP=/path/frame-####.png saves a few frames, then quits.
  if (System.getenv("VOODOO_SNAP") != null && frameCount % 150 == 0) saveNext = true;

  updateCamera(t);
  drawStars(t);
  drawFlyingStars(t);

  int copies = mirror ? 4 : 1;
  for (int c = 0; c < copies; c++) {
    float sx = (c == 1 || c == 3) ? -1 : 1;
    float sy = (c >= 2) ? -1 : 1;
    for (Strand s : strands) s.render(mirror ? 0.55 : 1.0, sx, sy);
  }
  drawTitle();
  if (saveNext) {
    save(System.getenv("VOODOO_SNAP").replace("####", nf(frameCount, 4)));
    println("frame " + frameCount + " fps " + nf(frameRate, 0, 1));
    saveNext = false;
    if (frameCount >= 1800) exit();
  }
}
boolean saveNext = false;

// Flying camera: it always moves forward along its heading and steers
// smoothly towards a target — usually the head of one of the light strands,
// switching every few seconds — so it swoops through and around the lights,
// overshoots, loops back, and banks into its turns. It never reverses.
float wander(float t, float seed, float range) {
  return (noise(t, seed) - 0.5) * 2.6 * range;
}

int chase = 0;
float nextChase = 0;
final float CAM_SPEED = 4.35;    // world units per frame
final float TURN_RATE = 0.0113;   // how quickly the heading follows the steering direction
final float STEER_RATE = 0.0083;  // how quickly the steering direction follows the target
PVector smoothTarget = new PVector(), steer = new PVector(0, 0, -1);
// Occasional cruise changes: every so often pick slower (-15%), normal or
// faster (+15%) and ease into it gradually.
float speedFactor = 1, speedGoal = 1, nextSpeedChange = 12;
float bank = 0;

void updateCamera(float t) {
  if (prevEye == null) {              // first frame: start outside, facing in
    eye.set(0, -200, 2400);
    fwd.set(0, 0, -1);
    steer.set(0, 0, -1);
  }
  if (t > nextChase) {
    chase = (int) random(numStrands);   // only chase strands in the main cloud
    nextChase = t + random(7, 13);
  }
  PVector head = strands[chase].count > 0 ? strands[chase].at(0) : new PVector();
  // Drift the target ahead/around the strand so we sweep past, not just tail it.
  target.set(head.x + wander(t * 0.1, 5, 250), head.y + wander(t * 0.1, 7, 250), head.z + wander(t * 0.1, 9, 250));
  // Pull back towards the middle if we've wandered too far out.
  if (eye.mag() > 2600) target.set(0, 0, 0);
  // Ease the target itself so switching strands never jerks the heading.
  if (prevEye == null) smoothTarget.set(target);
  smoothTarget.lerp(target, 0.0056);

  // Two-stage smoothing: the steering direction eases towards the target,
  // and the heading eases towards the steering direction, so the turn rate
  // itself ramps up and down gently instead of changing abruptly.
  PVector desired = PVector.sub(smoothTarget, eye).normalize();
  steer = PVector.lerp(steer, desired, STEER_RATE).normalize();
  PVector oldFwd = fwd.copy();
  fwd = PVector.lerp(fwd, steer, TURN_RATE).normalize();

  if (t > nextSpeedChange) {
    float r = random(1);
    speedGoal = r < 0.3 ? 0.85 : (r < 0.6 ? 1.15 : 1.0);
    nextSpeedChange = t + random(10, 20);
  }
  speedFactor = lerp(speedFactor, speedGoal, 0.004);   // ~4s ease
  float speed = CAM_SPEED * speedFactor;
  eye.add(PVector.mult(fwd, speed));

  // Stars stream past according to the camera's real motion.
  if (prevEye != null) travel.add(PVector.sub(eye, prevEye));
  prevEye = eye.copy();

  // Parallel-transport the up vector, then bank into turns plus a slow roll.
  camRight = fwd.cross(camUp).normalize();
  camUp = camRight.cross(fwd).normalize();
  float lateral = PVector.sub(fwd, oldFwd).dot(camRight);
  bank = lerp(bank, lateral * 2.0, 0.03);
  rollRate = bank + 0.003 * (noise(t * 0.03, 91) - 0.5) * 2;
  PVector r = PVector.add(PVector.mult(camRight, cos(rollRate)), PVector.mult(camUp, sin(rollRate)));
  PVector u = PVector.sub(PVector.mult(camUp, cos(rollRate)), PVector.mult(camRight, sin(rollRate)));
  camRight = r; camUp = u;

  PVector look = PVector.add(eye, fwd);
  perspective(PI / 2.8, width / (float) height, 5, 30000);
  camera(eye.x, eye.y, eye.z, look.x, look.y, look.z, camUp.x, camUp.y, camUp.z);
}

void makeStars() {
  for (int i = 0; i < NUM_STARS; i++) {
    PVector v = PVector.random3D();
    v.mult(random(3000, 9000));
    stars[i] = v;
    float r = random(1);
    starSize[i] = r < 0.7 ? 1.5 : (r < 0.94 ? 2.5 : 3.5);
    starPhase[i] = random(TWO_PI);
    starHue[i] = random(1) < 0.5 ? random(200, 240) : random(30, 60);
  }
  for (int i = 0; i < NUM_FLY; i++) {
    fly[i] = new PVector(random(FLY_BOX), random(FLY_BOX), random(FLY_BOX));
  }
}

float wrapf(float v) {
  v = v % FLY_BOX;
  return v < 0 ? v + FLY_BOX : v;
}

// Stars live in a cube that wraps around the camera; moving the cube's
// offset along the view direction makes them stream past like flying.
void drawFlyingStars(float t) {
  flySpeed = 5.6 + 2.25 * sin(t * 0.06);
  travel.add(PVector.mult(fwd, flySpeed - CAM_SPEED * 0.5));  // a little extra rush
  float half = FLY_BOX / 2;
  float streak = flySpeed * 5;

  strokeWeight(2);
  beginShape(LINES);
  for (int i = 0; i < NUM_FLY; i++) {
    // position relative to the camera, wrapped into [-half, half)
    float x = wrapf(fly[i].x - travel.x) - half;
    float y = wrapf(fly[i].y - travel.y) - half;
    float z = wrapf(fly[i].z - travel.z) - half;
    float d = sqrt(x * x + y * y + z * z);
    float a = constrain(1 - d / half, 0, 1);
    if (a <= 0) continue;
    a = a * a * 100;
    float h = (i % 2 == 0) ? 215 : 45;
    float wx = eye.x + x, wy = eye.y + y, wz = eye.z + z;
    stroke(h, 15, 100, a);
    vertex(wx, wy, wz);
    stroke(h, 15, 100, 0);
    vertex(wx + fwd.x * streak, wy + fwd.y * streak, wz + fwd.z * streak);
  }
  endShape();
}

void drawStars(float t) {
  float[] sizes = { 1.5, 2.5, 3.5 };
  for (float sz : sizes) {
    strokeWeight(sz);
    beginShape(POINTS);
    for (int i = 0; i < NUM_STARS; i++) {
      if (starSize[i] != sz) continue;
      float tw = 0.6 + 0.4 * sin(t * 1.7 + starPhase[i]);
      stroke(starHue[i], 20, 100, (sz == 1.5 ? 50 : 75) * tw);
      vertex(stars[i].x, stars[i].y, stars[i].z);
    }
    endShape();
  }
}

class Strand {
  PVector[] pts = new PVector[TRAIL];
  int head = 0, count = 0;
  float hue;
  // Each axis blends two drifting sinusoids with Perlin noise, so paths
  // swirl but never settle into a repeating Lissajous figure.
  float[] f1 = new float[3], f2 = new float[3], p1 = new float[3], p2 = new float[3];
  float[] tf1 = new float[3], tf2 = new float[3];
  float[] axAmp = new float[3], tAxAmp = new float[3], seed = new float[3];
  float speed, tSpeed, noiseT;

  PVector home;      // centre of this strand's wandering
  float scale;       // overall size of its orbit
  float widthMul;    // distant strands are drawn fatter so they stay visible

  Strand(float h, PVector home, float scale) {
    this.home = home;
    this.scale = scale;
    widthMul = home.mag() > 0 ? 2.2 : 1.3;
    hue = (h + 360) % 360;
    randomise(true);
  }

  void randomise(boolean snap) {
    for (int a = 0; a < 3; a++) {
      tf1[a] = random(0.12, 0.4) * (random(1) < 0.5 ? -1 : 1);
      tf2[a] = random(0.25, 0.65) * (random(1) < 0.5 ? -1 : 1);
      tAxAmp[a] = random(550, 1000) * scale;
      if (snap) {
        f1[a] = tf1[a]; f2[a] = tf2[a];
        p1[a] = random(TWO_PI); p2[a] = random(TWO_PI);
        axAmp[a] = tAxAmp[a];
        seed[a] = random(1000);
      }
    }
    tSpeed = random(0.7, 1.4);
    if (snap) speed = tSpeed;
  }

  void morph() { randomise(false); }

  void update(float t) {
    for (int a = 0; a < 3; a++) {
      f1[a] = lerp(f1[a], tf1[a], 0.002);
      f2[a] = lerp(f2[a], tf2[a], 0.002);
      axAmp[a] = lerp(axAmp[a], tAxAmp[a], 0.003);
    }
    speed = lerp(speed, tSpeed, 0.003);
    float step = MOTION_SPEED * speed / 60.0;
    noiseT += step * 0.05;
    float[] c = new float[3];
    for (int a = 0; a < 3; a++) {
      // advance phases incrementally so frequency drift stays smooth
      p1[a] += f1[a] * step;
      p2[a] += f2[a] * step;
      float wave = 0.65 * sin(p1[a]) + 0.35 * sin(p2[a]);
      // very slow noise only drifts the centre of the strand's orbit
      float drift = (noise(seed[a], noiseT) - 0.5) * 1300 * scale;
      c[a] = home.array()[a] + axAmp[a] * wave + drift;
    }
    pts[head] = new PVector(c[0], c[1], c[2]);
    head = (head + 1) % TRAIL;
    if (count < TRAIL) count++;
    hue = (hue + 0.08) % 360;
  }

  PVector at(int i) { // i = 0 newest ... count-1 oldest
    return pts[(head - 1 - i + TRAIL * 2) % TRAIL];
  }

  void render(float intensity, float sx, float sy) {
    if (count < 3) return;
    // Camera-facing ribbons with a soft profile texture: wide coloured
    // halo, mid glow, and a thin white-hot core.
    ribbon(sx, sy, 70 * widthMul, 100, 30 * intensity);
    ribbon(sx, sy, 22 * widthMul, 90, 65 * intensity);
    ribbon(sx, sy, 6 * widthMul, 15, 100 * intensity);
    // Bright flare at the head.
    PVector p = at(0);
    PVector c = new PVector(sx * p.x, sy * p.y, p.z);
    tint(hue, 80, 100, 80 * intensity);
    billboard(c, 70 * widthMul);
    tint(0, 0, 100, 100 * intensity);
    billboard(c, 16 * widthMul);
    noTint();
  }

  void ribbon(float sx, float sy, float halfW, float sat, float alpha) {
    noStroke();
    textureMode(NORMAL);
    textureWrap(CLAMP);
    beginShape(TRIANGLE_STRIP);
    texture(ribbonTex);
    PVector prevN = null;
    for (int i = 0; i < count; i++) {
      PVector p = at(i);
      // tangent over a wide window so tiny steps don't make it jitter
      PVector a = at(max(0, i - 4)), b = at(min(count - 1, i + 4));
      PVector pos = new PVector(sx * p.x, sy * p.y, p.z);
      PVector tan = new PVector(sx * (a.x - b.x), sy * (a.y - b.y), a.z - b.z);
      PVector view = PVector.sub(eye, pos);
      PVector n = tan.cross(view);
      float m = n.mag();
      // when the strand points straight at the camera the side vector is
      // ill-defined: reuse the previous one instead
      // sine of the angle between the strand and the line of sight
      float sinA = m / max(1e-6, tan.mag() * view.mag());
      if (sinA < 1e-3) {
        if (prevN == null) continue;
        n = prevN.copy();
      } else {
        n.div(m);
        if (prevN != null) {
          if (n.dot(prevN) < 0) n.mult(-1);
          n = PVector.lerp(prevN, n, 0.5).normalize();
        }
      }
      prevN = n.copy();
      float k = 1.0 - i / (float) (count - 1);      // 1 at head, 0 at tail
      n.mult(halfW * (0.35 + 0.65 * k));            // taper towards the tail
      float h = (hue - i * 0.8 + 360) % 360;
      // fade where the strand points at the camera, where a flat ribbon
      // would fan out into spikes
      float edgeOn = constrain(sinA * 4, 0, 1);
      tint(h, sat, 100, alpha * pow(k, 1.4) * edgeOn);
      vertex(pos.x - n.x, pos.y - n.y, pos.z - n.z, 0, 0.5);
      vertex(pos.x + n.x, pos.y + n.y, pos.z + n.z, 1, 0.5);
    }
    endShape();
  }
}

// Horizontal glow profile: bright centre falling off smoothly to the edges.
PImage makeRibbonTexture(int n) {
  PImage g = createImage(n, 4, ARGB);
  g.loadPixels();
  for (int x = 0; x < n; x++) {
    float d = abs(x - (n - 1) / 2.0) / ((n - 1) / 2.0);
    float a = exp(-d * d * 4.5) * (1 - d);
    for (int y = 0; y < 4; y++) g.pixels[y * n + x] = color(0, 0, 100, a * 100);
  }
  g.updatePixels();
  return g;
}

// Camera-facing textured quad of half-size r centred on c.
void billboard(PVector c, float r) {
  float rx = camRight.x * r, ry = camRight.y * r, rz = camRight.z * r;
  float ux = camUp.x * r, uy = camUp.y * r, uz = camUp.z * r;
  noStroke();
  textureMode(NORMAL);
  beginShape(QUADS);
  texture(glow);
  vertex(c.x - rx - ux, c.y - ry - uy, c.z - rz - uz, 0, 0);
  vertex(c.x + rx - ux, c.y + ry - uy, c.z + rz - uz, 1, 0);
  vertex(c.x + rx + ux, c.y + ry + uy, c.z + rz + uz, 1, 1);
  vertex(c.x - rx + ux, c.y - ry + uy, c.z - rz + uz, 0, 1);
  endShape();
}

PImage makeGlowSprite(int n) {
  PImage g = createImage(n, n, ARGB);
  g.loadPixels();
  for (int y = 0; y < n; y++) {
    for (int x = 0; x < n; x++) {
      float d = dist(x, y, n / 2.0, n / 2.0) / (n / 2.0);
      float a = constrain(1 - d, 0, 1);
      a = pow(a, 2.2);
      g.pixels[y * n + x] = color(0, 0, 100, a * 100);
    }
  }
  g.updatePixels();
  return g;
}

void keyPressed() {
  if (key == ' ') reset();
  else if (key == 'm' || key == 'M') mirror = !mirror;
  else if (key == '+' || key == '=') { numStrands = min(16, numStrands + 1); reset(); }
  else if (key == '-' || key == '_') { numStrands = max(1, numStrands - 1); reset(); }
  else if (key == 's' || key == 'S') saveFrame("voodoo-####.png");
  else if (key == 't' || key == 'T') titleStart = millis();
}

// ---- Title -------------------------------------------------------------
// Pre-rendered once: a crisp text layer plus a low-res blurred copy that is
// scaled up to make a soft halo. Both are drawn additively over the scene.
void makeTitle() {
  int d = pixelDensity;
  int tw = width * d, th = height / 4 * d;
  PFont f = createFont("Futura-Medium", 96 * d * width / 1920.0, true);

  titleSharp = createGraphics(tw, th);
  titleSharp.beginDraw();
  titleSharp.clear();
  titleSharp.textFont(f);
  titleSharp.textAlign(CENTER, CENTER);
  titleSharp.fill(255);
  titleSharp.text(TITLE, tw / 2, th / 2);
  titleSharp.endDraw();

  titleHalo = blurredCopy(titleSharp, 4, 2);       // tight glow
  titleHaloWide = blurredCopy(titleSharp, 8, 5);   // wide, soft bloom
}

PGraphics blurredCopy(PGraphics src, int shrink, int radius) {
  PGraphics g = createGraphics(src.width / shrink, src.height / shrink);
  g.beginDraw();
  g.clear();
  g.image(src, 0, 0, g.width, g.height);
  g.filter(BLUR, radius);
  g.endDraw();
  return g;
}

void drawTitle() {
  if (!SHOW_TITLE) return;
  if (titleStart < 0) titleStart = millis();
  float e = (millis() - titleStart) / 1000.0;
  if (e > TITLE_SECS) return;
  // fade in over 2s, hold, fade out over the last 3s
  float a = min(constrain(e / 2.0, 0, 1), constrain((TITLE_SECS - e) / 3.0, 0, 1));
  a = a * a * (3 - 2 * a);
  float pulse = 0.85 + 0.15 * sin(e * 2.5);
  float h = (e * 25 + 280) % 360;

  pushStyle();
  hint(DISABLE_DEPTH_TEST);
  camera();
  perspective();
  imageMode(CENTER);
  float y = height / 2.0, w = width, hh = height / 4.0;
  tint(h, 90, 100, 100 * a * pulse);
  image(titleHaloWide, width / 2.0, y, w, hh);
  image(titleHaloWide, width / 2.0, y, w, hh);
  tint((h + 30) % 360, 75, 100, 90 * a * pulse);
  image(titleHalo, width / 2.0, y, w, hh);
  tint(h, 20, 100, 95 * a);
  image(titleSharp, width / 2.0, y, w, hh);
  popStyle();
}
