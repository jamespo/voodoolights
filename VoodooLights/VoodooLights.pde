// VoodooLights — a homage to the classic "Voodoo Lights" screensaver.
// Glowing strands of coloured light swoop through 3D space, leaving
// long fading trails that blend additively where they cross.
//
// Keys:
//   SPACE  new random pattern
//   m      toggle kaleidoscope mirroring
//   +/-    more / fewer strands
//   s      save a screenshot
//   ESC    quit

final int TRAIL = 320;          // points kept per strand
int numStrands = 7;
boolean mirror = true;

Strand[] strands;
PImage glow;                 // soft glow sprite
float camRotY, camRotX;
float lastMorph;

void settings() {
  fullScreen(P3D);
  smooth(8);
}

void setup() {
  frameRate(60);
  colorMode(HSB, 360, 100, 100, 100);
  glow = makeGlowSprite(64);
  noCursor();
  reset();
}

void reset() {
  strands = new Strand[numStrands];
  float baseHue = random(360);
  for (int i = 0; i < numStrands; i++) {
    strands[i] = new Strand(baseHue + i * (360.0 / numStrands) + random(-20, 20));
  }
  lastMorph = millis();
}

void draw() {
  background(0);
  blendMode(ADD);
  hint(DISABLE_DEPTH_TEST);

  float t = millis() / 1000.0;

  // Every ~25s gently re-roll the motion so the pattern keeps evolving.
  if (millis() - lastMorph > 25000) {
    for (Strand s : strands) s.morph();
    lastMorph = millis();
  }

  for (Strand s : strands) s.update(t);
  if (frameCount == 600 && System.getenv("VOODOO_SNAP") != null) { saveNext = true; }

  translate(width / 2, height / 2, 0);
  camRotY += 0.0021;
  camRotX = sin(t * 0.07) * 0.5;
  rotateY(camRotY);
  rotateX(camRotX);
  float sc = min(width, height) / 900.0;
  scale(sc);

  int copies = mirror ? 4 : 1;
  for (int c = 0; c < copies; c++) {
    pushMatrix();
    if (c == 1) scale(-1, 1, 1);
    if (c == 2) scale(1, -1, 1);
    if (c == 3) scale(-1, -1, 1);
    for (Strand s : strands) s.render(mirror ? 0.55 : 1.0);
    popMatrix();
  }
  if (saveNext) { save(System.getenv("VOODOO_SNAP")); exit(); }
}
boolean saveNext = false;

class Strand {
  PVector[] pts = new PVector[TRAIL];
  int head = 0, count = 0;
  float hue;
  // Each axis is a sum of two sinusoids; frequencies/phases drift.
  float[] f1 = new float[3], f2 = new float[3], p1 = new float[3], p2 = new float[3];
  float[] tf1 = new float[3], tf2 = new float[3];
  float amp;

  Strand(float h) {
    hue = (h + 360) % 360;
    randomise(true);
  }

  void randomise(boolean snap) {
    for (int a = 0; a < 3; a++) {
      tf1[a] = random(0.15, 0.55) * (random(1) < 0.5 ? -1 : 1);
      tf2[a] = random(0.4, 1.3) * (random(1) < 0.5 ? -1 : 1);
      if (snap) {
        f1[a] = tf1[a]; f2[a] = tf2[a];
        p1[a] = random(TWO_PI); p2[a] = random(TWO_PI);
      }
    }
    amp = random(260, 380);
  }

  void morph() { randomise(false); }

  void update(float t) {
    for (int a = 0; a < 3; a++) {
      f1[a] = lerp(f1[a], tf1[a], 0.002);
      f2[a] = lerp(f2[a], tf2[a], 0.002);
      // advance phases incrementally so frequency drift stays smooth
      p1[a] += f1[a] / 60.0;
      p2[a] += f2[a] / 60.0;
    }
    float x = amp * (0.7 * sin(p1[0]) + 0.3 * sin(p2[0]));
    float y = amp * (0.7 * sin(p1[1]) + 0.3 * cos(p2[1]));
    float z = amp * (0.7 * cos(p1[2]) + 0.3 * sin(p2[2]));
    pts[head] = new PVector(x, y, z);
    head = (head + 1) % TRAIL;
    if (count < TRAIL) count++;
    hue = (hue + 0.08) % 360;
  }

  PVector at(int i) { // i = 0 newest ... count-1 oldest
    return pts[(head - 1 - i + TRAIL * 2) % TRAIL];
  }

  void render(float intensity) {
    if (count < 2) return;
    noFill();
    // Glow passes: wide & faint -> thin & hot.
    float[] weights = { 70, 40, 20, 9, 3.5 };
    float[] alphas  = { 5, 9, 18, 45, 90 };
    float[] sats    = { 100, 100, 95, 70, 25 };
    for (int pass = 0; pass < weights.length; pass++) {
      strokeWeight(weights[pass]);
      beginShape();
      for (int i = 0; i < count; i++) {
        float k = 1.0 - i / (float) (count - 1);        // 1 at head, 0 at tail
        float fade = pow(k, 1.6);
        float h = (hue - i * 0.6 + 360) % 360;
        stroke(h, sats[pass], 100, alphas[pass] * fade * intensity);
        PVector p = at(i);
        vertex(p.x, p.y, p.z);
      }
      endShape();
    }
    // Bright flare at the head.
    PVector p = at(0);
    pushMatrix();
    translate(p.x, p.y, p.z);
    rotateX(-camRotX);
    rotateY(-camRotY);
    tint(hue, 80, 100, 90 * intensity);
    imageMode(CENTER);
    image(glow, 0, 0, 200, 200);
    tint(0, 0, 100, 100 * intensity);
    image(glow, 0, 0, 50, 50);
    popMatrix();
  }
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
}
