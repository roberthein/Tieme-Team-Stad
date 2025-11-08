// Top-down race game (Processing – Java-mode)
// Besturing: ↑ gas, ↓ rem/achteruit, ←/→ sturen. R/N = nieuwe baan + thema.

// ================== Camera ==================
float camX, camY;            // camera positie volgt de speler
float cameraLerp = 0.12;     // hoe “snel” de camera volgt (0..1)

// ================== Baan/Track ==================
ArrayList<PVector> controlepunten = new ArrayList<PVector>(); // grove vorm baan (gesloten)
ArrayList<PVector> middenlijn    = new ArrayList<PVector>();  // gesamplede middenlijn
ArrayList<PVector> binnenrand    = new ArrayList<PVector>();  // binnenrand van de baan
ArrayList<PVector> buitenrand    = new ArrayList<PVector>();  // buitenrand van de baan
float[] koers;                 // richting (radialen) langs de baan
float[] halveBreedte;          // halve baanbreedte per sample (px)

int SAMPLES = 900;             // aantal samples (punten) rond de baan
int CTRL_POINTS = 22;          // aantal controlepunten voor Catmull-Rom
float BASIS_RADIUS_X = 1400;
float BASIS_RADIUS_Y = 1100;
float GEM_HALVE_BREEDTE = 100;

PVector startA, startB;        // start/finish lijn
float baanMinX, baanMaxX, baanMinY, baanMaxY;

// ================== Thema’s/Kleuren ==================
String themaNaam = "Bos";
int achtergrond1, achtergrond2, asfalt;
float themaFwdOpBaan = 0.0, themaFwdOff = 0.0;
float themaZijOpBaan = 0.0, themaZijOff = 0.0;

int kerbA, kerbB, lijnKleur;   // kerb-kleuren & middenstreep

// ================== Scenery / omgeving ==================
class Boom { float x,y,r; Boom(float x,float y,float r){this.x=x;this.y=y;this.r=r;} }
ArrayList<Boom> bomen = new ArrayList<Boom>();
int AANTAL_BOMEN = 620;

// Thematisch decor (geen verkeersborden)
enum DecorSoort { STEEN, PLAS, SNEEUWHOOP, IJSBROK, LAVA, PARASOL, PLANT }
class Decor { DecorSoort soort; float x,y,hoek,sch; int c1,c2;
  Decor(DecorSoort s,float x,float y,float hoek,float sch,int c1,int c2){soort=s;this.x=x;this.y=y;this.hoek=hoek;this.sch=sch;this.c1=c1;this.c2=c2;}
}
ArrayList<Decor> decor = new ArrayList<Decor>();

// ================== Speler ==================
float autoX, autoY, autoKoers; // positie + richting speler
float vx, vy;                  // snelheidscomponenten
float autoRadius = 12;         // botsradius
float versnellen = 0.19;
float remmen     = 0.22;
float basisStuur = 0.092;      // stuurdemping (hogere waarde = scherper)
boolean pOmhoog, pOmlaag, pLinks, pRechts;
float vorigeAutoX, vorigeAutoY;

// Slipsporen (twee achterbanden)
class SlipSegment { PVector a,b; float dikte; int leven; SlipSegment(PVector a,PVector b,float d){this.a=a;this.b=b;this.dikte=d;this.leven=240;} }
ArrayList<SlipSegment> slipsporen = new ArrayList<SlipSegment>();

// ================== Ronden / HUD ==================
int ronden = 0;
int besteRondeMs = -1;
int rondeStartMs;
int laatsteFinishMs = -5000;
float spelerIndex = 0; // “waar” de speler op de baan zit (sample-index)

// ================== AI (tegenstanders) ==================
class AutoAI {
  // Doorlopende index over de baan (kan > SAMPLES lopen, voorkomt sprongen bij start/finish)
  float continueIndex;
  float v;          // snelheid in “samples per frame”
  float maxV;       // topsnelheid in sample-space
  float accel;      // acceleratiefactor
  float zijdeling;  // laterale offset t.o.v. de middenlijn (in px)
  int kleur;

  int ronden = 0;

  PVector pos = new PVector();
  float koersRad = 0;

  AutoAI(float contIdx, float maxV, float accel, float zijdeling, int kleur) {
    this.continueIndex = contIdx; this.maxV = maxV; this.accel = accel; this.zijdeling = zijdeling; this.kleur = kleur;
    float h = monsterKoers(contIdx);
    koersRad = h;
    PVector c = monsterMidden(contIdx), n = monsterNormaal(contIdx);
    pos.set(c.x + zijdeling*n.x, c.y + zijdeling*n.y);
  }

  void update(ArrayList<AutoAI> allen) {
    if (raceToestand != RACE_LOPEND) {
      // Alleen houding bijwerken (op grid, tijdens countdown)
      float idxW = wrapIndex(continueIndex);
      PVector c = monsterMidden(idxW);
      PVector n = monsterNormaal(idxW);
      pos.set(c.x + zijdeling*n.x, c.y + zijdeling*n.y);
      // soepele heading (voorkomt jitter)
      koersRad = slerpHoek(koersRad, monsterKoers(idxW), 0.35);
      return;
    }

    float prevCont = continueIndex;

    // Bochtinschatting vooruit → beetje “remmen” op hoge kromming
    float kromming = abs(hoekDelta(monsterKoers(continueIndex), monsterKoers(continueIndex + 16)));
    float curvPenalty = constrain(map(kromming, 0, 0.70, 1.0, 0.52), 0.52, 1.0);

    // Simpele “verkeer-voor-je” rem
    float gapPenalty = 1.0;
    for (AutoAI o : allen) if (o != this) {
      float gap = o.continueIndex - continueIndex;
      while (gap <= 0) gap += SAMPLES;                 // breng in zelfde ronde
      if (gap < 24) gapPenalty = min(gapPenalty, map(gap, 0, 24, 0.32, 1.0));
    }

    float doelV = maxV * curvPenalty * gapPenalty * 1.02;
    v += (doelV - v) * accel;

    continueIndex += v;
    if (floor(prevCont / SAMPLES) < floor(continueIndex / SAMPLES)) ronden++;

    float idxW = wrapIndex(continueIndex);
    PVector c = monsterMidden(idxW);
    PVector n = monsterNormaal(idxW);
    pos.set(c.x + zijdeling*n.x, c.y + zijdeling*n.y);

    float hDoel = monsterKoers(idxW);
    koersRad = slerpHoek(koersRad, hDoel, 0.35);
  }

  void teken() {
    pushMatrix();
    translate(pos.x, pos.y);
    rotate(koersRad);
    noStroke();
    fill(0, 60);
    ellipse(3, 10, 24, 10); // schaduw
    stroke(20);
    strokeWeight(1.1);
    fill(kleur);
    rectMode(CENTER);
    float L=34, W=18;
    rect(0,0,L,W,4);
    noStroke(); fill(30,40,50,180); rect(4,0,14,10,3); // cockpit
    fill(255,220); rect(L*0.38,0,4,8,1);               // koplamp
    popMatrix();
  }
}
ArrayList<AutoAI> tegenstanders = new ArrayList<AutoAI>();

// ================== Race-toestand ==================
final int RACE_COUNTDOWN = 0;
final int RACE_LOPEND    = 1;
int raceToestand = RACE_COUNTDOWN;
int startOmMs = 0;

// ================== Minimap ==================
float miniW = 260, miniH = 260, miniPad = 8;
float miniSchaal = 1, miniCx = 0, miniCy = 0;

// ================== Setup / Draw ==================
void setup() {
  size(1080, 820);
  smooth(8);
  kiesWillekeurigThema();
  genereerBaanEnWereld();
}

void draw() {
  // Camera volgt de speler iets vertraagd
  camX = lerp(camX, autoX, cameraLerp);
  camY = lerp(camY, autoY, cameraLerp);

  tekenAchtergrond(camX, camY);

  pushMatrix();
  translate(width*0.5f - camX, height*0.5f - camY);

  tekenWeg();
  tekenKerbs();
  tekenMiddenstreep();
  tekenStartLijn();
  tekenDecor();
  tekenBomen();

  // Speler updaten en tekenen
  if (raceToestand == RACE_LOPEND) werkSpelerFysicaBij();
  else werkSpelerPoseBij();
  tekenSlipsporen();
  tekenSpeler();

  // AI updaten + botsingen oplossen + tekenen
  for (AutoAI b : tegenstanders) b.update(tegenstanders);
  losAIBotsingenOp();
  for (AutoAI b : tegenstanders) b.teken();

  popMatrix();

  werkRondenBij();
  tekenHUD();
  tekenMinimap();

  if (raceToestand == RACE_COUNTDOWN) tekenAftellen();
}

// ================== Thema’s ==================
void kiesWillekeurigThema() {
  int t = (int)random(4);
  if (t==0) { // BOS
    themaNaam = "Bos";
    achtergrond1 = color(74,130,60); achtergrond2 = color(84,150,70);
    asfalt = color(68,68,74);
    kerbA = color(220, 50, 45); kerbB = color(245);
    lijnKleur = color(250, 250, 250);
    themaFwdOpBaan=0.000; themaFwdOff=0.000; themaZijOpBaan=0.000; themaZijOff=0.000;
  } else if (t==1) { // ICE
    themaNaam = "Ice";
    achtergrond1 = color(185,205,225); achtergrond2 = color(210,230,250);
    asfalt = color(180,190,210);
    kerbA = color(120,170,255); kerbB = color(245);
    lijnKleur = color(240);
    themaFwdOpBaan=+0.005; themaFwdOff=+0.005; themaZijOpBaan=+0.010; themaZijOff=+0.010;
  } else if (t==2) { // VULKAAN
    themaNaam = "Vulkaan";
    achtergrond1 = color(38,30,28); achtergrond2 = color(54,40,36);
    asfalt = color(30,30,32);
    kerbA = color(230,60,20); kerbB = color(255,190,40);
    lijnKleur = color(255,180,80);
    themaFwdOpBaan=-0.002; themaFwdOff=-0.004; themaZijOpBaan=-0.004; themaZijOff=-0.006;
  } else { // STRAND
    themaNaam = "Strand";
    achtergrond1 = color(228,209,150); achtergrond2 = color(240,223,168);
    asfalt = color(123,116,105);
    kerbA = color(255); kerbB = color(230,210,160);
    lijnKleur = color(255);
    themaFwdOpBaan=0.000; themaFwdOff=-0.015; themaZijOpBaan=0.000; themaZijOff=-0.015;
  }
}

// ================== Genereren van baan en wereld ==================
void genereerBaanEnWereld() {
  // 1) Controlepunten (ruwe vorm)
  controlepunten.clear();
  float cx = 0, cy = 0;
  for (int i=0;i<CTRL_POINTS;i++) {
    float t = TWO_PI * i / CTRL_POINTS;
    float rx = BASIS_RADIUS_X, ry = BASIS_RADIUS_Y;

    float m1 = 0.22 * sin(2.0*t + 0.3);
    float m2 = 0.15 * sin(3.0*t + 1.3);
    float m3 = 0.11 * sin(5.0*t + 2.1);
    float n  = 0.12 * (noise(cos(t)*1.7f, sin(t)*1.7f) - 0.5);
    float radMul = 1.0 + m1 + m2 + m3 + n;
    if (random(1) < 0.10) radMul *= 0.62; // af en toe een “chicane”-achtige indeuk

    float x = cx + rx * radMul * cos(t) + random(-45, 45);
    float y = cy + ry * radMul * sin(t) + random(-45, 45);
    controlepunten.add(new PVector(x,y));
  }

  // 2) Samples over gesloten Catmull-Rom spline
  middenlijn.clear(); binnenrand.clear(); buitenrand.clear();
  koers = new float[SAMPLES];
  halveBreedte = new float[SAMPLES];

  baanMinX = baanMinY =  1e9;
  baanMaxX = baanMaxY = -1e9;

  for (int i=0;i<SAMPLES;i++) {
    float tt = (float)i / SAMPLES;
    float fx = tt * CTRL_POINTS;
    int p1 = floor(fx) % CTRL_POINTS;
    int p0 = (p1 - 1 + CTRL_POINTS) % CTRL_POINTS;
    int p2 = (p1 + 1) % CTRL_POINTS;
    int p3 = (p1 + 2) % CTRL_POINTS;
    float lt = fx - floor(fx);

    // Catmull-Rom voor positie
    PVector C = catmull(controlepunten.get(p0), controlepunten.get(p1), controlepunten.get(p2), controlepunten.get(p3), lt);
    middenlijn.add(C);

    // kleine stap vooruit voor tangent → koers
    float eps = 1.0/ SAMPLES;
    float fx2 = (tt + eps) * CTRL_POINTS;
    int q1 = floor(fx2) % CTRL_POINTS;
    int q0 = (q1 - 1 + CTRL_POINTS) % CTRL_POINTS;
    int q2 = (q1 + 1) % CTRL_POINTS;
    int q3 = (q1 + 2) % CTRL_POINTS;
    float lt2 = fx2 - floor(fx2);
    PVector C2 = catmull(controlepunten.get(q0), controlepunten.get(q1), controlepunten.get(q2), controlepunten.get(q3), lt2);
    PVector tan = PVector.sub(C2, C);
    float h = atan2(tan.y, tan.x);
    koers[i] = h;

    // breedte varieert subtiel
    float w = GEM_HALVE_BREEDTE * (0.92 + 0.25 * noise(i*0.015f));
    halveBreedte[i] = w;

    // binnen- en buitenrand + wereld-bounds
    PVector nrm = new PVector(-tan.y, tan.x); nrm.normalize();
    PVector In = new PVector(C.x - nrm.x*w, C.y - nrm.y*w);
    PVector Ou = new PVector(C.x + nrm.x*w, C.y + nrm.y*w);
    binnenrand.add(In); buitenrand.add(Ou);

    baanMinX = min(baanMinX, min(In.x, Ou.x));
    baanMaxX = max(baanMaxX, max(In.x, Ou.x));
    baanMinY = min(baanMinY, min(In.y, Ou.y));
    baanMaxY = max(baanMaxY, max(In.y, Ou.y));
  }

  // 3) Start/finish-lijn
  startA = binnenrand.get(0).copy();
  startB = buitenrand.get(0).copy();

  // 4) AI aanmaken (kleur in HSB voor variatie)
  int aantalAI = 7;
  tegenstanders.clear();
  colorMode(HSB, 360,100,100,100);
  for (int i=0;i<aantalAI;i++) {
    float mV = random(0.92, 1.22);
    float ac = random(0.06, 0.10);
    int k  = color((i*50+40)%360, 80, 95);
    tegenstanders.add(new AutoAI(SAMPLES-10, mV, ac, 0, k)); // echte index wordt in grid gezet
  }
  colorMode(RGB,255,255,255,255);

  // 5) F1-grid vóór de finish
  plaatsStartGridVoorFinish();

  // Camera & resets
  camX = autoX; camY = autoY;
  ronden = 0; besteRondeMs = -1;
  rondeStartMs = millis();
  laatsteFinishMs = millis() - 5000;
  slipsporen.clear();

  // 6) Omgeving
  genereerBomen();
  genereerDecor();

  // 7) Minimap schalen
  miniCx = (baanMinX + baanMaxX)*0.5f;
  miniCy = (baanMinY + baanMaxY)*0.5f;
  float wereldW = (baanMaxX - baanMinX);
  float wereldH = (baanMaxY - baanMinY);
  float availW = miniW - 2*miniPad;
  float availH = miniH - 2*miniPad;
  miniSchaal = min(availW / wereldW, availH / wereldH);

  // 8) Countdown starten
  raceToestand = RACE_COUNTDOWN;
  startOmMs = millis() + 3200;
}

// F1-startopstelling vlak vóór de finishlijn (2-aan-2, verspringend)
void plaatsStartGridVoorFinish() {
  int totaal = 1 + tegenstanders.size();
  int rijen = (int)ceil(totaal / 2.0f);
  int rijStap = 18; // afstand in sample-space tussen rijen
  float gridZij = GEM_HALVE_BREEDTE * 0.36;
  int basisIdx = SAMPLES - 10;

  ArrayList<Float> slotIdx = new ArrayList<Float>();
  ArrayList<Float> slotZij = new ArrayList<Float>();

  for (int r=0; r<rijen; r++) {
    float idxRij = wrapIndex(basisIdx - r*rijStap);
    float idxL = wrapIndex(idxRij - 1);
    float idxR = wrapIndex(idxRij - 3);
    slotIdx.add(idxL); slotZij.add(-gridZij);
    if (slotIdx.size() < totaal) { slotIdx.add(idxR); slotZij.add(+gridZij); }
  }

  // Speler
  float pIdx = slotIdx.get(0), pZij = slotZij.get(0);
  PVector c = monsterMidden(pIdx);
  PVector n = monsterNormaal(pIdx);
  autoX = c.x + pZij * n.x;
  autoY = c.y + pZij * n.y;
  autoKoers = monsterKoers(pIdx);
  vx=vy=0; vorigeAutoX=autoX; vorigeAutoY=autoY;

  // AI
  int s=1;
  for (AutoAI b : tegenstanders) {
    float si = slotIdx.get(s), sl = slotZij.get(s);
    float cont = alignContinue(SAMPLES-10, si); // net vóór de finish
    b.continueIndex = cont;
    b.zijdeling = sl;
    PVector cc = monsterMidden(si), nn = monsterNormaal(si);
    b.pos.set(cc.x + sl*nn.x, cc.y + sl*nn.y);
    b.koersRad = monsterKoers(si);
    b.v = 0;
    s++;
  }
}

// ================== Sampling & wiskunde helpers ==================
PVector catmull(PVector p0, PVector p1, PVector p2, PVector p3, float t) {
  // Standaard Catmull-Rom interpolatie voor soepele bochten (gesloten)
  float t2 = t*t, t3 = t2*t;
  float x = 0.5f * ((2*p1.x) + (-p0.x + p2.x)*t + (2*p0.x - 5*p1.x + 4*p2.x - p3.x)*t2 + (-p0.x + 3*p1.x - 3*p2.x + p3.x)*t3);
  float y = 0.5f * ((2*p1.y) + (-p0.y + p2.y)*t + (2*p0.y - 5*p1.y + 4*p2.y - p3.y)*t2 + (-p0.y + 3*p1.y - 3*p2.y + p3.y)*t3);
  return new PVector(x,y);
}
float wrapIndex(float i){ while(i<0) i+=SAMPLES; while(i>=SAMPLES) i-=SAMPLES; return i; }

PVector monsterMidden(float fidx){
  // Interpoleer tussen twee naburige samplepunten op de middenlijn
  fidx = wrapIndex(fidx);
  int i0 = (int)floor(fidx);
  int i1 = (i0 + 1) % SAMPLES;
  float t = fidx - i0;
  PVector a = middenlijn.get(i0), b = middenlijn.get(i1);
  return new PVector(lerp(a.x,b.x,t), lerp(a.y,b.y,t));
}
float kortsteHoekDelta(float a, float b){
  float d = ((b - a + PI) % (TWO_PI)) - PI;
  return d;
}
float lerpHoek(float a, float b, float t){ return a + kortsteHoekDelta(a,b) * t; }
float slerpHoek(float a, float b, float t){ return lerpHoek(a,b,constrain(t,0,1)); }

float monsterKoers(float fidx){
  // Interpoleer koers (richting) zonder sprong over -π/π
  fidx = wrapIndex(fidx);
  int i0 = (int)floor(fidx);
  int i1 = (i0 + 1) % SAMPLES;
  float t = fidx - i0;
  return lerpHoek(koers[i0], koers[i1], t);
}
PVector monsterNormaal(float fidx){
  float h = monsterKoers(fidx);
  return new PVector(-sin(h), cos(h));
}
float monsterHalveBreedte(float fidx){
  fidx = wrapIndex(fidx);
  int i0 = (int)floor(fidx), i1 = (i0 + 1) % SAMPLES;
  float t = fidx - i0;
  return lerp(halveBreedte[i0], halveBreedte[i1], t);
}

int dichtstbijIndex(float x, float y) {
  // Zoek dichtstbijzijnde sample op de middenlijn (brute force, maar snel genoeg)
  int best = 0; float bestD2 = 1e12;
  for (int i=0;i<SAMPLES;i++) {
    PVector c = middenlijn.get(i);
    float dx = x - c.x, dy = y - c.y;
    float d2 = dx*dx + dy*dy;
    if (d2 < bestD2) { bestD2=d2; best=i; }
  }
  return best;
}

// Projecteer een wereld-positie p terug naar (index, zijdeling) in de buurt van een gok-index
void projecteerPosNabij(PVector p, float gokIndex, int venster, float[] uit) {
  gokIndex = wrapIndex(gokIndex);
  float bestD2 = 1e18;
  float bestIdx = gokIndex;
  float bestZij = 0;

  for (int k=-venster; k<=venster; k++) {
    int j0 = ((int)gokIndex + k + SAMPLES) % SAMPLES;
    int j1 = (j0 + 1) % SAMPLES;
    PVector a = middenlijn.get(j0), b = middenlijn.get(j1);
    float t = projectieOpSegment(a, b, p);
    float tc = constrain(t, 0, 1);
    PVector q = lerpP(a, b, tc);

    float h = lerpHoek(koers[j0], koers[j1], tc);
    PVector n = new PVector(-sin(h), cos(h));
    float zij = (p.x - q.x)*n.x + (p.y - q.y)*n.y;

    float d2 = distKw(p, q);
    if (d2 < bestD2) {
      bestD2 = d2;
      bestIdx = wrapIndex(j0 + tc);
      bestZij = zij;
    }
  }

  uit[0] = bestIdx;
  uit[1] = bestZij;
}

// Breng een “wrapped” index in de buurt van een referentie continue index (rondetelling intact)
float alignContinue(float refCont, float wrappedIdx) {
  float k = round((refCont - wrappedIdx) / SAMPLES);
  return wrappedIdx + k * SAMPLES;
}

float projectieOpSegment(PVector a, PVector b, PVector p) {
  float vx = b.x - a.x, vy = b.y - a.y;
  float wx = p.x - a.x, wy = p.y - a.y;
  float vv = vx*vx + vy*vy;
  if (vv <= 1e-6) return 0;
  return (wx*vx + wy*vy) / vv;
}
PVector lerpP(PVector a, PVector b, float t){ return new PVector(lerp(a.x,b.x,t), lerp(a.y,b.y,t)); }
float distKw(PVector a, PVector b){ float dx=a.x-b.x, dy=a.y-b.y; return dx*dx+dy*dy; }

// ================== Teken functies ==================
void tekenWeg() {
  // Asfalt
  noStroke();
  fill(asfalt);
  beginShape(QUAD_STRIP);
  for (int i=0;i<SAMPLES;i++) { PVector o = buitenrand.get(i), in = binnenrand.get(i); vertex(o.x, o.y); vertex(in.x, in.y); }
  vertex(buitenrand.get(0).x, buitenrand.get(0).y); vertex(binnenrand.get(0).x, binnenrand.get(0).y);
  endShape();

  // Subtiele randcontour
  stroke(0,28); noFill();
  beginShape(); for (int i=0;i<SAMPLES;i++){ PVector in = binnenrand.get(i); vertex(in.x, in.y);} endShape(CLOSE);
  beginShape(); for (int i=0;i<SAMPLES;i++){ PVector o = buitenrand.get(i); vertex(o.x, o.y);} endShape(CLOSE);
}

void tekenKerbs() {
  // Gestreepte kerbs aan beide zijden
  float kerbW = 10;
  int strepen = 36;
  for (int i=0;i<SAMPLES;i++){
    int i1 = (i+1)%SAMPLES;
    boolean streep = (i % (SAMPLES/strepen) < (SAMPLES/strepen)/2);
    int c = streep ? kerbA : kerbB;

    float h = koers[i];
    PVector n = new PVector(-sin(h), cos(h));

    // binnen-kerb
    PVector a0 = binnenrand.get(i), a1 = binnenrand.get(i1);
    PVector a0o = new PVector(a0.x - n.x*kerbW, a0.y - n.y*kerbW);
    PVector a1o = new PVector(a1.x - n.x*kerbW, a1.y - n.y*kerbW);

    noStroke(); fill(c);
    beginShape();
    vertex(a0.x, a0.y); vertex(a1.x, a1.y); vertex(a1o.x, a1o.y); vertex(a0o.x, a0o.y);
    endShape(CLOSE);

    // buiten-kerb
    PVector b0 = buitenrand.get(i), b1 = buitenrand.get(i1);
    PVector b0o = new PVector(b0.x + n.x*kerbW, b0.y + n.y*kerbW);
    PVector b1o = new PVector(b1.x + n.x*kerbW, b1.y + n.y*kerbW);
    beginShape();
    vertex(b0.x, b0.y); vertex(b1.x, b1.y); vertex(b1o.x, b1o.y); vertex(b0o.x, b0o.y);
    endShape(CLOSE);
  }
}

void tekenMiddenstreep() {
  // Gestreepte middenlijn (dash-gap)
  stroke(lijnKleur);
  float w = 4;
  strokeWeight(w);
  float dash = 22, gap = 18;
  float acc = 0;
  for (int i=0;i<SAMPLES;i++) {
    int i1 = (i+1)%SAMPLES;
    PVector c0 = middenlijn.get(i), c1 = middenlijn.get(i1);
    float seg = dist(c0.x,c0.y,c1.x,c1.y);
    float s = 0;
    while (s < seg) {
      float pos = acc % (dash+gap);
      float len = (pos < dash) ? min(dash - pos, seg - s) : min((dash+gap) - pos, seg - s);
      boolean teken = pos < dash;
      if (teken) line(c0.x + (c1.x-c0.x)*(s/seg), c0.y + (c1.y-c0.y)*(s/seg),
                      c0.x + (c1.x-c0.x)*((s+len)/seg), c0.y + (c1.y-c0.y)*((s+len)/seg));
      s += len; acc += len;
    }
  }
}

void tekenStartLijn() {
  stroke(255); strokeWeight(4);
  line(startA.x, startA.y, startB.x, startB.y);
  stroke(0,40); strokeWeight(1);
  line(lerp(startA.x,startB.x,0.5), lerp(startA.y,startB.y,0.5), startB.x, startB.y);
}

void tekenAchtergrond(float cx, float cy) {
  // Procedurale achtergrond (gras/sneeuw/sand/lava) zonder vignet
  loadPixels();
  for (int y=0; y<height; y+=2) {
    for (int x=0; x<width; x+=2) {
      int idx = y*width + x;
      float wx = (x - width*0.5f) + cx;
      float wy = (y - height*0.5f) + cy;
      float n = noise(wx*0.003f, wy*0.003f);
      int c = lerpColor(achtergrond1, achtergrond2, (themaNaam=="Vulkaan") ? n*0.45f : n*0.7f);
      if (idx>=0 && idx<pixels.length) {
        pixels[idx]=c;
        if (x+1<width) pixels[idx+1]=c;
        if (y+1<height) pixels[idx+width]=c;
        if (x+1<width && y+1<height) pixels[idx+width+1]=c;
      }
    }
  }
  updatePixels();
}

void genereerBomen() {
  bomen.clear();
  float W = BASIS_RADIUS_X*1.7f, H = BASIS_RADIUS_Y*1.7f;
  int tries = 0;
  while (bomen.size() < AANTAL_BOMEN && tries < AANTAL_BOMEN*140) {
    tries++;
    float x = random(-W, W), y = random(-H, H), r = random(10, 18);
    if (puntOpWeg(x, y)) continue;         // geen bomen óp de baan
    boolean ok = true;
    for (Boom t : bomen) if (dist(x,y,t.x,t.y) < (r + t.r + 12)) { ok=false; break; }
    if (ok) bomen.add(new Boom(x,y,r));
  }
}

void genereerDecor() {
  decor.clear();

  // Themaspecifiek: langs buitenkant van bochten plaatsen we wat objecten.
  for (int i=0;i<SAMPLES;i+= max(14,(int)random(16,28))) {
    float h = koers[i];
    PVector c = middenlijn.get(i);
    PVector n = new PVector(-sin(h), cos(h));
    float w = halveBreedte[i];
    float zijde = (random(1) < 0.5)? 1:-1;
    PVector p = new PVector(c.x + n.x * (w + random(22, 70)) * zijde, c.y + n.y * (w + random(22, 70)) * zijde);

    if (themaNaam=="Bos") {
      if (random(1)<0.55) decor.add(new Decor(DecorSoort.STEEN, p.x,p.y, random(TWO_PI), random(10,20), color(95), color(60)));
      else decor.add(new Decor(DecorSoort.PLAS, p.x,p.y, 0, random(16,26), color(60,120,200), color(180,210,255)));
    } else if (themaNaam=="Ice") {
      if (random(1)<0.6) decor.add(new Decor(DecorSoort.SNEEUWHOOP, p.x,p.y, 0, random(16,28), color(245), color(220)));
      else decor.add(new Decor(DecorSoort.IJSBROK, p.x,p.y, random(TWO_PI), random(14,22), color(205,230,255), color(170,215,250)));
    } else if (themaNaam=="Vulkaan") {
      if (random(1)<0.65) decor.add(new Decor(DecorSoort.LAVA, p.x,p.y, 0, random(18,28), color(240,70,20), color(255,180,60)));
      else decor.add(new Decor(DecorSoort.STEEN, p.x,p.y, random(TWO_PI), random(12,22), color(40), color(25)));
    } else { // Strand
      if (random(1)<0.55) decor.add(new Decor(DecorSoort.PARASOL, p.x,p.y, random(TWO_PI), random(10,16), color(255), color(230,210,160)));
      else decor.add(new Decor(DecorSoort.PLANT, p.x,p.y, random(TWO_PI), random(12,18), color(90,150,90), color(70,110,70)));
    }
  }
}

void tekenDecor() {
  noStroke();
  for (Decor d : decor) {
    pushMatrix();
    translate(d.x, d.y);
    rotate(d.hoek);
    switch (d.soort) {
      case STEEN:
        fill(d.c2); ellipse(2, d.sch*0.3, d.sch*1.1, d.sch*0.5);
        fill(d.c1); ellipse(0, 0, d.sch*1.2, d.sch*0.8);
        fill(255,40); ellipse(-d.sch*0.2, -d.sch*0.15, d.sch*0.3, d.sch*0.2);
        break;
      case PLAS:
        fill(0,30); ellipse(3, d.sch*0.4, d.sch*1.3, d.sch*0.5);
        fill(d.c1); ellipse(0, 0, d.sch*1.6, d.sch);
        noFill(); stroke(d.c2); strokeWeight(2); ellipse(0,0,d.sch*1.6,d.sch); noStroke();
        break;
      case SNEEUWHOOP:
        fill(255,60); ellipse(3, d.sch*0.3, d.sch*1.3, d.sch*0.5);
        fill(d.c1); ellipse(0, 0, d.sch*1.6, d.sch);
        fill(255,90); ellipse(-d.sch*0.2, -d.sch*0.2, d.sch*0.6, d.sch*0.4);
        break;
      case IJSBROK:
        fill(0,35); quad(3,3,  d.sch*0.8,2,  d.sch*0.8,d.sch*0.4, 2,d.sch*0.5);
        fill(d.c1);
        beginShape();
        vertex(0,-d.sch*0.5); vertex(d.sch*0.6,-d.sch*0.2); vertex(d.sch*0.5,d.sch*0.4); vertex(-d.sch*0.2,d.sch*0.5); vertex(-d.sch*0.6,0);
        endShape(CLOSE);
        fill(d.c2,120); triangle(-d.sch*0.2,-d.sch*0.2, d.sch*0.4,0, 0,d.sch*0.3);
        break;
      case LAVA:
        fill(0,50); ellipse(3, d.sch*0.5, d.sch*1.4, d.sch*0.6);
        fill(d.c1); ellipse(0,0,d.sch*1.7,d.sch*1.2);
        fill(d.c2,180); ellipse(-d.sch*0.3,-d.sch*0.2,d.sch*0.7,d.sch*0.5);
        break;
      case PARASOL:
        fill(0,35); ellipse(2, d.sch*0.5, d.sch*1.1, d.sch*0.5);
        stroke(120,90,60); strokeWeight(2); line(0,0, 0,d.sch*0.9); noStroke();
        fill(255); ellipse(0,0,d.sch*1.6,d.sch*1.1);
        fill(230,210,160); arc(0,0,d.sch*1.6,d.sch*1.1, PI, TWO_PI);
        break;
      case PLANT:
        fill(0,35); ellipse(1.5, d.sch*0.4, d.sch, d.sch*0.4);
        fill(d.c1); ellipse(0,0,d.sch*0.6,d.sch*0.4);
        fill(d.c2); ellipse(d.sch*0.2,-d.sch*0.1,d.sch*0.5,d.sch*0.3);
        break;
    }
    popMatrix();
  }
}

void tekenBomen() {
  noStroke();
  if (themaNaam=="Bos") {
    for (Boom t : bomen) {
      fill(20,60,25,90); ellipse(t.x + 3, t.y + t.r*0.7, t.r*1.5, t.r*0.7);
      fill(36,110,44);   ellipse(t.x, t.y, t.r*2.0, t.r*2.0);
      fill(48,140,60,220); ellipse(t.x - t.r*0.25, t.y - t.r*0.3, t.r*1.6, t.r*1.6);
    }
  } else if (themaNaam=="Ice") {
    for (Boom t : bomen) {
      fill(150,170,190,80); ellipse(t.x + 2, t.y + t.r*0.6, t.r*1.4, t.r*0.6);
      fill(235,245,255);    ellipse(t.x, t.y, t.r*1.9, t.r*1.9);
      fill(210,230,255,200);ellipse(t.x - t.r*0.2, t.y - t.r*0.25, t.r*1.4, t.r*1.4);
    }
  } else if (themaNaam=="Vulkaan") {
    for (Boom t : bomen) {
      fill(0,0,0,100); ellipse(t.x + 2, t.y + t.r*0.6, t.r*1.6, t.r*0.7);
      fill(40,30,28);  ellipse(t.x, t.y, t.r*2.0, t.r*2.0);
      fill(220,80,20,150); ellipse(t.x - t.r*0.2, t.y - t.r*0.3, t.r*0.8, t.r*0.8);
    }
  } else { // Strand
    for (Boom t : bomen) {
      fill(150,130,90,60); ellipse(t.x + 2, t.y + t.r*0.6, t.r*1.6, t.r*0.7);
      fill(232,214,160);   ellipse(t.x, t.y, t.r*2.1, t.r*2.1);
      fill(205,185,135,200); ellipse(t.x - t.r*0.2, t.y - t.r*0.3, t.r*1.3, t.r*1.3);
    }
  }
}

// ================== Geometrie helpers ==================
boolean puntOpWeg(float x, float y) {
  int i = dichtstbijIndex(x,y);
  PVector c = middenlijn.get(i);
  PVector n = monsterNormaal(i);
  float lat = (x - c.x)*n.x + (y - c.y)*n.y;
  return abs(lat) <= halveBreedte[i];
}
float lijnZijde(PVector a, PVector b, float x, float y) { return (b.x-a.x)*(y-a.y) - (b.y-a.y)*(x-a.x); }
float hoekDelta(float a, float b){ float d=(b-a+PI)%(TWO_PI)-PI; if(d<-PI)d+=TWO_PI; return d; }

// ================== Speler fysica (met dubbele bandensporen) ==================
void werkSpelerPoseBij() {
  int i = dichtstbijIndex(autoX, autoY);
  autoKoers = koers[i];
}

PVector wielWereld(float x,float y,float h, float asAchter, float lateraal){
  // asAchter: negatief = naar achteren; lateraal: - links, + rechts
  float tx = cos(h), ty = sin(h);
  float nx = -ty, ny = tx;
  return new PVector(x + tx*asAchter + nx*lateraal, y + ty*asAchter + ny*lateraal);
}

void werkSpelerFysicaBij() {
  float voorwaarts = 0;
  if (pOmhoog) voorwaarts += versnellen;
  if (pOmlaag) voorwaarts -= remmen;

  float h = autoKoers;
  float tx = cos(h), ty = sin(h);
  float nx = -ty, ny = tx;

  float vVoor = vx*tx + vy*ty;
  float vZij  = vx*nx + vy*ny;

  float snelheid = sqrt(vx*vx + vy*vy);
  float stuur = (pLinks?-1:0) + (pRechts?1:0);
  float stuurFactor = constrain(map(snelheid, 0, 12, 0.85, 1.30), 0.85, 1.30);
  autoKoers += stuur * basisStuur * stuurFactor;

  float drift = constrain(abs(stuur) * map(snelheid, 0, 10, 0.0, 0.7), 0.0, 0.7);
  vVoor += voorwaarts;

  boolean opWeg = puntOpWeg(autoX, autoY);
  float fwdBase   = opWeg ? 0.989 : 0.972;
  float zijBase   = opWeg ? 0.972 : 0.950;
  float zijDrift  = opWeg ? 0.985 : 0.970;

  fwdBase   += opWeg ? themaFwdOpBaan : themaFwdOff;
  zijBase   += opWeg ? themaZijOpBaan : themaZijOff;
  zijDrift  += opWeg ? themaZijOpBaan : themaZijOff;

  fwdBase   = constrain(fwdBase,   0.92, 0.999);
  zijBase   = constrain(zijBase,   0.92, 0.999);
  zijDrift  = constrain(zijDrift,  0.92, 0.999);

  float zijFric = lerp(zijBase, zijDrift, drift);

  vVoor *= fwdBase;
  vZij  *= zijFric;
  vZij  *= (1.0 - 0.06 * drift);
  autoKoers += 0.009 * vZij;

  vx = vVoor*tx + vZij*nx;
  vy = vVoor*ty + vZij*ny;

  float maxS = opWeg ? 10.2 : 3.6;
  float s = sqrt(vx*vx + vy*vy);
  if (s > maxS) { float k = maxS/s; vx*=k; vy*=k; }

  // Positie bijwerken
  PVector wielL_oud = wielWereld(autoX,autoY,autoKoers,-9.5, -8.0);
  PVector wielR_oud = wielWereld(autoX,autoY,autoKoers,-9.5, +8.0);

  vorigeAutoX = autoX; vorigeAutoY = autoY;
  autoX += vx; autoY += vy;

  // Botsing met bomen/omgeving
  for (Boom t: bomen) {
    float dx = autoX - t.x, dy = autoY - t.y;
    float minD = autoRadius + t.r;
    float d2 = dx*dx + dy*dy;
    if (d2 < minD*minD) {
      float d = max(0.0001, sqrt(d2)), ux = dx/d, uy = dy/d, overlap = minD - d;
      autoX += ux*overlap; autoY += uy*overlap;
      float vn = vx*ux + vy*uy; vx -= 1.9*vn*ux; vy -= 1.9*vn*uy; vx*=0.55; vy*=0.55;
    }
  }

  // Slipsporen (achterbanden)
  PVector wielL_nu = wielWereld(autoX,autoY,autoKoers,-9.5, -8.0);
  PVector wielR_nu = wielWereld(autoX,autoY,autoKoers,-9.5, +8.0);
  float slip = abs(vZij);
  boolean hardRem = pOmlaag && vVoor > 0.2;
  if (opWeg && (slip > 0.8 || hardRem) && (dist(wielL_nu.x,wielL_nu.y,wielL_oud.x,wielL_oud.y) > 0.2)) {
    slipsporen.add(new SlipSegment(new PVector(wielL_oud.x,wielL_oud.y), new PVector(wielL_nu.x,wielL_nu.y), 2.2));
    slipsporen.add(new SlipSegment(new PVector(wielR_oud.x,wielR_oud.y), new PVector(wielR_nu.x,wielR_nu.y), 2.2));
    if (slipsporen.size()>1200) { for (int k2=0;k2<200;k2++) if (!slipsporen.isEmpty()) slipsporen.remove(0); }
  }

  // Botsing speler vs AI (wereldruimte separatie + lokale projectie + ronde-align)
  for (AutoAI b : tegenstanders) {
    float dx = autoX - b.pos.x, dy = autoY - b.pos.y;
    float minD = autoRadius + autoRadius;
    float d2 = dx*dx + dy*dy;
    if (d2 < minD*minD) {
      float d = max(0.0001, sqrt(d2)), ux = dx/d, uy = dy/d, overlap = (minD - d);
      autoX += ux*overlap*0.6; autoY += uy*overlap*0.6;
      b.pos.x -= ux*overlap*0.4; b.pos.y -= uy*overlap*0.4;

      float vn = vx*ux + vy*uy; vx -= 1.5*vn*ux; vy -= 1.5*vn*uy; vx*=0.80; vy*=0.80;

      float[] res = new float[2];
      float gok = b.continueIndex;
      projecteerPosNabij(b.pos, gok, 6, res);
      float wrapped = res[0];
      b.continueIndex = alignContinue(gok, wrapped);
      float doelZij = res[1];
      b.zijdeling = lerp(b.zijdeling, doelZij, 0.7);
      float hw = monsterHalveBreedte(b.continueIndex)*0.92;
      b.zijdeling = constrain(b.zijdeling, -hw, hw);
      b.koersRad = slerpHoek(b.koersRad, monsterKoers(b.continueIndex), 0.5);
    }
  }
}

void tekenSlipsporen() {
  for (int i=slipsporen.size()-1; i>=0; i--) {
    SlipSegment s = slipsporen.get(i);
    stroke(0, map(s.leven, 0, 240, 0, 95));
    strokeWeight(s.dikte);
    line(s.a.x, s.a.y, s.b.x, s.b.y);
    s.leven -= 3;
    if (s.leven <= 0) slipsporen.remove(i);
  }
}

void tekenSpeler() {
  pushMatrix();
  translate(autoX, autoY);
  rotate(autoKoers);
  noStroke(); fill(0, 60); ellipse(3, 10, 24, 10); // schaduw
  stroke(20); strokeWeight(1.2);
  fill(210,40,40); rectMode(CENTER); float L=38, W=20; rect(0,0,L,W,4);
  noStroke(); fill(30,40,50,180); rect(4,0,16,12,3);
  fill(255,220); rect(L*0.4,0,5,9,2);
  popMatrix();
}

// ================== AI botsingen oplossen ==================
void losAIBotsingenOp() {
  if (raceToestand != RACE_LOPEND) return;

  float[] contVoor = new float[tegenstanders.size()];
  for (int i=0;i<tegenstanders.size();i++) contVoor[i] = tegenstanders.get(i).continueIndex;

  // Een paar iteraties om “stapelen” te stabiliseren
  for (int it=0; it<2; it++) {
    for (int i=0;i<tegenstanders.size();i++) {
      for (int j=i+1;j<tegenstanders.size();j++) {
        AutoAI A = tegenstanders.get(i), B = tegenstanders.get(j);
        float dx = B.pos.x - A.pos.x, dy = B.pos.y - A.pos.y;
        float minD = 2*autoRadius;
        float d2 = dx*dx + dy*dy;
        if (d2 < minD*minD) {
          float d = max(0.0001, sqrt(d2)), ux = dx/d, uy = dy/d, overlap = minD - d;
          A.pos.x -= ux*overlap*0.5; A.pos.y -= uy*overlap*0.5;
          B.pos.x += ux*overlap*0.5; B.pos.y += uy*overlap*0.5;
          A.v *= 0.97; B.v *= 0.97;
        }
      }
    }
    // Projecteer terug naar baan nabij vorige continue index + lane smooth
    float[] res = new float[2];
    for (int i=0;i<tegenstanders.size();i++) {
      AutoAI C = tegenstanders.get(i);
      projecteerPosNabij(C.pos, contVoor[i], 6, res);
      float wrapped = res[0];
      C.continueIndex = alignContinue(contVoor[i], wrapped);
      float doelZij = res[1];
      C.zijdeling = lerp(C.zijdeling, doelZij, 0.7);
      float hw = monsterHalveBreedte(C.continueIndex)*0.92;
      C.zijdeling = constrain(C.zijdeling, -hw, hw);
      C.koersRad = slerpHoek(C.koersRad, monsterKoers(C.continueIndex), 0.5);
    }
  }
}

// ================== Ronden & HUD ==================
void werkRondenBij() {
  int i = dichtstbijIndex(autoX, autoY);
  spelerIndex = i;
  float zijde = lijnZijde(startA, startB, autoX, autoY);
  float prevZijde = lijnZijde(startA, startB, vorigeAutoX, vorigeAutoY);
  boolean nabijStart = (abs(i - 0) < 30 || abs(i - SAMPLES) < 30);
  if (raceToestand == RACE_LOPEND && prevZijde < 0 && zijde >= 0 && nabijStart && millis() - laatsteFinishMs > 1800) {
    ronden++;
    int nu = millis();
    int rondeMs = nu - rondeStartMs;
    if (rondeMs > 1500 && (besteRondeMs < 0 || rondeMs < besteRondeMs)) besteRondeMs = rondeMs;
    rondeStartMs = nu; laatsteFinishMs = nu;
  }
}

void tekenHUD() {
  // Eenvoudig HUD-paneel linksboven
  pushStyle();
  rectMode(CORNER);

  // Positiebepaling (let op: speler gebruikt ronden*SAMPLES + i; AI gebruikt continueIndex)
  float spelerProg = ronden * SAMPLES + spelerIndex;
  int voor = 0;
  for (AutoAI b : tegenstanders) {
    float progB = b.continueIndex;
    if (progB > spelerProg) voor++;
  }
  int positie = voor + 1;
  int veld = tegenstanders.size() + 1;

  fill(0, 155); noStroke();
  rect(12, 12, 360, 150, 8);

  float snelheid = sqrt(vx*vx + vy*vy);
  fill(255); textAlign(LEFT, TOP); textSize(16);
  text("Positie: " + positie + "/" + veld, 24, 20);
  text("Ronden:  " + ronden, 24, 40);
  text("Snelheid: " + nf(snelheid, 1, 2), 24, 60);
  int rondeTijd = millis() - rondeStartMs;
  text("Rondetijd: " + formatMs(rondeTijd), 24, 80);
  String best = (besteRondeMs < 0) ? "-" : formatMs(besteRondeMs);
  text("Snelste:   " + best, 160, 80);
  text("Thema: " + themaNaam, 24, 102);

  // Controls onder minimap
  fill(0, 140); rect(width-300, 12 + miniH + 8, 288, 60, 8);
  fill(255); text("↑ gas  ↓ rem  ←/→ sturen   R/N nieuwe baan", width-288, 20 + miniH + 8);

  popStyle();
}

String formatMs(int ms) {
  int sec = ms / 1000;
  int msec = ms % 1000;
  return nf(sec, 2) + "." + nf(msec, 3);
}

// ================== Minimap ==================
void tekenMinimap() {
  pushStyle();
  rectMode(CORNER);

  float x0 = width - miniW - 12, y0 = 12;
  noStroke(); fill(0, 150); rect(x0, y0, miniW, miniH, 8);

  pushMatrix();
  translate(x0 + miniW*0.5f, y0 + miniH*0.5f);
  scale(miniSchaal);
  translate(-miniCx, -miniCy);

  noStroke(); fill(110);
  beginShape(QUAD_STRIP);
  for (int i=0;i<SAMPLES;i++) { PVector o = buitenrand.get(i), in = binnenrand.get(i); vertex(o.x, o.y); vertex(in.x, in.y); }
  vertex(buitenrand.get(0).x, buitenrand.get(0).y); vertex(binnenrand.get(0).x, binnenrand.get(0).y);
  endShape();

  stroke(40); strokeWeight(1/miniSchaal); noFill();
  beginShape(); for (int i=0;i<SAMPLES;i++){ PVector in = binnenrand.get(i); vertex(in.x, in.y);} endShape(CLOSE);
  beginShape(); for (int i=0;i<SAMPLES;i++){ PVector o = buitenrand.get(i); vertex(o.x, o.y);} endShape(CLOSE);

  // Viewport
  rectMode(CENTER);
  noFill(); stroke(255); strokeWeight(1/miniSchaal);
  rect(camX, camY, width, height);

  // Auto’s
  noStroke(); fill(220,40,40); ellipse(autoX, autoY, 6/miniSchaal, 6/miniSchaal); // speler
  for (AutoAI b: tegenstanders) { fill(240); ellipse(b.pos.x, b.pos.y, 5/miniSchaal, 5/miniSchaal); }

  popMatrix();
  popStyle();
}

// ================== Countdown ==================
void tekenAftellen() {
  int resterend = max(0, startOmMs - millis());
  if (resterend <= 0) { raceToestand = RACE_LOPEND; return; }

  // Geen zwarte overlay meer — alleen het cijfer of “GO!” in beeld
  pushStyle();
  fill(255); textAlign(CENTER, CENTER); textSize(80);
  String txt;
  if (resterend > 2400) txt = "3";
  else if (resterend > 1600) txt = "2";
  else if (resterend > 800) txt = "1";
  else txt = "GO!";
  text(txt, width*0.5f, height*0.5f);
  popStyle();
}

// ================== Input ==================
void keyPressed() {
  if (keyCode == UP)    pOmhoog = true;
  if (keyCode == DOWN)  pOmlaag = true;
  if (keyCode == LEFT)  pLinks  = true;
  if (keyCode == RIGHT) pRechts = true;
  if (key == 'r' || key == 'R' || key == 'n' || key == 'N') { kiesWillekeurigThema(); genereerBaanEnWereld(); }
}
void keyReleased() {
  if (keyCode == UP)    pOmhoog = false;
  if (keyCode == DOWN)  pOmlaag = false;
  if (keyCode == LEFT)  pLinks  = false;
  if (keyCode == RIGHT) pRechts = false;
}
