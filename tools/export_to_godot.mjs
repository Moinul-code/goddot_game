// Exports shared/{terrain,world,weapons}.js into godot/data/*.json
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { WORLD_SIZE, WORLD_HALF, WATER_LEVEL, POI_LIST, ROAD_SEGMENTS, sampleTerrainHeight, getRoadFactor } from '../shared/terrain.js';
import { generateWorld } from '../shared/world.js';
import { WEAPONS, AMMO_PACKS, SCOPES, MEDS, THROWABLES, ARMOR_REDUCE, HELM_MAX_HP, VEST_MAX_HP, BAG_EXTRA_CAP, ZONE_PHASES } from '../shared/weapons.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const outDir = path.resolve(__dirname, '../godot/data');
fs.mkdirSync(outDir, { recursive: true });

// 1. Heightmap grid (129x129 deterministic floats + road factor mask)
const SEG = 128;
const heights = [];
const roads = [];
let minH = Infinity, maxH = -Infinity;
for (let iz = 0; iz <= SEG; iz++) {
  const z = -WORLD_HALF + (iz / SEG) * WORLD_SIZE;
  for (let ix = 0; ix <= SEG; ix++) {
    const x = -WORLD_HALF + (ix / SEG) * WORLD_SIZE;
    const h = Number(sampleTerrainHeight(x, z, []).toFixed(3));
    const r = Number(getRoadFactor(x, z).toFixed(3));
    heights.push(h);
    roads.push(r);
    if (h < minH) minH = h;
    if (h > maxH) maxH = h;
  }
}
fs.writeFileSync(path.join(outDir, 'heightmap.json'), JSON.stringify({
  worldSize: WORLD_SIZE,
  worldHalf: WORLD_HALF,
  waterLevel: WATER_LEVEL,
  segments: SEG,
  minH: Number(minH.toFixed(3)),
  maxH: Number(maxH.toFixed(3)),
  heights,
  roads
}));

// 2. World layout JSON
const world = generateWorld(1337);
fs.writeFileSync(path.join(outDir, 'world.json'), JSON.stringify({
  seed: 1337,
  worldSize: WORLD_SIZE,
  waterLevel: WATER_LEVEL,
  pois: POI_LIST,
  roads: ROAD_SEGMENTS,
  buildings: world.buildings,
  containers: world.containers,
  props: world.props,
  rocks: world.rocks,
  trees: world.trees,
  lootSpawns: world.lootSpawns
}));

// 3. Weapons, items, armor, blue zone schedule
fs.writeFileSync(path.join(outDir, 'weapons.json'), JSON.stringify({
  weapons: WEAPONS,
  ammoPacks: AMMO_PACKS,
  scopes: SCOPES,
  meds: MEDS,
  throwables: THROWABLES,
  armorReduce: ARMOR_REDUCE,
  helmMaxHp: HELM_MAX_HP,
  vestMaxHp: VEST_MAX_HP,
  bagExtraCap: BAG_EXTRA_CAP,
  zonePhases: ZONE_PHASES
}, null, 2));

console.log(`[export_to_godot] Exported heightmap (${heights.length} pts), world (${world.buildings.length} buildings, ${world.trees.length} trees, ${world.rocks.length} rocks), and weapons (${Object.keys(WEAPONS).length} guns) to godot/data/`);
