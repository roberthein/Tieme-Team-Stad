# Tieme-Team-Stad
A racing game for kids, built with Processing.

<p align="center">
  <img src="README/Screenshot1.png" width="24%">  <img src="README/Screenshot2.png" width="24%">  <img src="README/Screenshot3.png" width="24%">  <img src="README/Screenshot4.png" width="24%">
</p>

A tiny top-down racing game in **Processing 4 (Java mode)**. One file; hit Run and race a big procedural track against smooth AI. Variable names & comments are in **Dutch** (code stays readable).

---

## ✨ Features
- 🏁 **F1-style grid** + countdown start  
- 🛣️ **Procedural track** (wide & long); camera follows your car  
- 🌲❄️🌋🏖️ **Random themes**: Volcano, Ice, Forest, Beach
- 🤖 **Glitch-free AI** (continuous index, local reprojection, smoothed heading)  
- 🛞 **Dual tyre skid marks**  
- 🧭 **Minimap**, dashed centerline, kerbs

---

## 🎮 Controls
- **↑** gas &nbsp; **↓** brake/reverse  
- **← / →** steer  
- **R / N** new track + random theme

---

## ▶️ Run it
1. Install **Processing 4** and make sure you’re in **Java mode**.  
2. Create a new sketch, paste the single `.pde` file, and press **Run**.  
   _Or clone this repo and open the sketch in Processing._

---

## 🛠️ How it works (super short)
- Track = closed **Catmull–Rom spline** → sampled centerline → offset to inner/outer edges.  
- AI uses a **continuous track index** (no wrap jumps), collision **separation** in world space, then **reprojects** near its last index; headings are **slerp-smoothed**.  
- Themes swap palettes and simple decorative shapes; minimap renders the whole track with a live viewport box.

---

## 🔧 Customize
- Press **R/N** to reshuffle track + theme.  
- Tweak difficulty via AI `maxV` / `accel` or player grip constants in the physics section.

---

## 📄 License
**MIT** — have fun racing! 🚗💨
