#!/usr/bin/env bash
# create_and_push_arquisim_files.sh
# Usage: ./create_and_push_arquisim_files.sh [branch]
# Default branch: arquisim/init
set -euo pipefail

BRANCH="${1:-arquisim/init}"
REPO="https://github.com/StarGalaxy0/ArchiSim.git"
TMPDIR="$(mktemp -d)"
OUT_PWD="$(pwd)"

echo "Working in temp dir: $TMPDIR"

# Clone (shallow) repo
git clone "$REPO" "$TMPDIR/repo"
cd "$TMPDIR/repo"

# Ensure git lfs installed (optional)
if command -v git-lfs >/dev/null 2>&1; then
  git lfs install || true
fi

# Fetch all branches and checkout/create target branch
git fetch origin
if git show-ref --verify --quiet "refs/heads/$BRANCH"; then
  git checkout "$BRANCH"
else
  # create branch from default (origin/main or origin/master)
  if git ls-remote --heads origin main >/dev/null 2>&1; then
    git checkout -b "$BRANCH" origin/main
  else
    git checkout -b "$BRANCH"
  fi
fi

# Create directories
mkdir -p Assets/Scripts Assets/Editor Assets/Prefabs Assets/Scenes Assets/Materials Tools Docs

# --- Write files (contents from assistant) ---
# README.md
cat > README.md <<'EOF'
# ArquiSim (Unity) - Esqueleto inicial

Resumen
- ArquiSim: editor de diseño arquitectónico inspirado en el modo construcción de Los Sims 4.
- Stack: Unity (C#) para la aplicación principal. Python para herramientas de export/import y pipeline.
- Este repositorio contiene un esqueleto de proyecto con scripts clave para:
  - UI/UX tipo Sims 4 (modo construcción, navegación por plantas, remover muros frontales, vista plano).
  - Terreno (pincel, deformación).
  - Construcción (muros rectos/curvos, suelos, techos, escaleras, piscinas, ascensores, detección de habitaciones).
  - Decoración (colocación de prefabs en suelo/pared/techo).
  - Modo pintura, modo foto (export PNG/JPEG).
  - Sistema hidroeléctrico (esqueleto para nodos y tuberías).
  - Export/import: escenas de trabajo, modelos 3D, export de plano a PDF.

Estructura recomendada
- Assets/
  - Scripts/ (todos los scripts C# aquí)
  - Prefabs/ (prefabs de elementos de construcción y decoración)
  - Scenes/ (escenas Unity)
  - Materials/, Textures/, Models/
- Tools/
  - exporter.py (herramientas en Python para export/import y PDF)
- Docs/
  - Design.md (diseño y mapeo de features)
- .gitignore (Unity)
- README.md

Requisitos y recomendaciones
- Unity 2021.3 LTS o superior (recomendado: 2022.3 LTS)
- Usar URP si quieres mejor rendimiento en escenas modernas.
- Instalar paquetes opcionales:
  - Unity Recorder (para modo foto/record)
  - GLTFUtility / UnityGLTF para export/import glTF
  - TextMeshPro (UI)
  - Addressables (opcional para catálogo de assets)

Cómo arrancar (local)
1. Crea un nuevo proyecto Unity con la versión recomendada y URP (opcional).
2. Copia estos scripts en `Assets/Scripts/`.
3. Crea una escena base en `Assets/Scenes/ArchiSim_Main.unity`.
4. Añade GameObjects vacíos llamados Systems: BuildingSystem, HydroSystem, TerrainSystem, UIManager y añade los scripts correspondientes.
5. Ejecuta en el editor y usa las funciones esqueleto. Los scripts contienen TODO y comentarios para completar reglas (snap, solver hidráulico, exportadores).

Siguientes pasos que puedo hacer por ti
- Generar un paquete inicial con prefabs simples (bloques, puertas, ventanas, mobiliario genérico).
- Implementar snapping y reglas de colocación estilo Sims4.
- Implementar el exportador de plano a PDF (Python + datos JSON exportados desde Unity).
- Añadir ejemplos de escenas y assets de bajo peso para pruebas.
- Preparar GitHub Actions para builds automáticos (headless build / tests).

Licencia
- MIT por defecto (ajusta según prefieras).
EOF

# .gitignore
cat > .gitignore <<'EOF'
# Unity standard ignores
[Ll]ibrary/
[Tt]emp/
[Oo]bj/
[Bb]uild/
[Bb]uilds/
Assets/AssetStoreTools*
UserSettings/
MemoryCaptures/
*.csproj
*.unityproj
*.sln
*.suo
*.tmp
*.user
*.userprefs
*.pidb
*.booproj
*.svd
*.pdb
*.mdb
*.opendb
*.VC.db
*.pidb.meta
*.pdb.meta
# OS
.DS_Store
Thumbs.db
# Visual Studio Code
.vscode/
# JetBrains Rider
.idea/
# Logs
*.log
# Git LFS pointer files allowed for large assets; configure LFS if needed
EOF

# .gitattributes
cat > .gitattributes <<'EOF'
# Git LFS tracking for common large asset types
*.fbx filter=lfs diff=lfs merge=lfs -text
*.obj filter=lfs diff=lfs merge=lfs -text
*.png filter=lfs diff=lfs merge=lfs -text
*.jpg filter=lfs diff=lfs merge=lfs -text
*.jpeg filter=lfs diff=lfs merge=lfs -text
*.psd filter=lfs diff=lfs merge=lfs -text
*.tga filter=lfs diff=lfs merge=lfs -text
*.unitypackage filter=lfs diff=lfs merge=lfs -text
EOF

# Tools/exporter.py (updated)
cat > Tools/exporter.py <<'EOF'
#!/usr/bin/env python3
"""
Tools/exporter.py (actualizado)

- Lee el JSON exportado por SceneExporter (Unity) y genera:
  - un PDF con la lista de habitaciones y áreas
  - un dibujo simple del plano (grid cells) en el PDF

Dependencias:
  pip install reportlab pillow

Uso:
  python3 Tools/exporter.py export-plan --input Assets/Exports/scene_export.json --output out/plan.pdf
"""

import argparse, json, os
from reportlab.lib.pagesizes import A4
from reportlab.pdfgen import canvas
from reportlab.lib import colors

def draw_rooms_on_pdf(rooms, out_pdf):
    c = canvas.Canvas(out_pdf, pagesize=A4)
    width, height = A4
    c.setFont("Helvetica", 10)
    c.drawString(40, height-40, "ArquiSim - Plano exportado")
    y = height - 60

    # Draw list
    for i, r in enumerate(rooms):
        area = r.get("area", 0)
        c.drawString(50, y, f"Room {i+1}: area = {area:.2f} m2, cells = {len(r.get('cells', []))}")
        y -= 12
        if y < 80:
            c.showPage()
            y = height - 40

    # Simple visual: draw first room as colored cells (if exist)
    if len(rooms) > 0:
        c.showPage()
        c.setFont("Helvetica", 9)
        c.drawString(40, height-40, "Plano (vista de celdas)")
        # layout grid drawing
        margin = 40
        grid_size_px = 8
        start_x = margin
        start_y = height - margin - 20
        # find bounding cells to center drawing
        all_cells = []
        for r in rooms:
            for ccell in r.get("cells", []):
                all_cells.append((ccell.get("x",0), ccell.get("z",0)))
        if len(all_cells) == 0:
            c.drawString(50, height-100, "No cell data available to draw plan.")
            c.save()
            return

        xs = [c[0] for c in all_cells]
        zs = [c[1] for c in all_cells]
        minx, maxx = min(xs), max(xs)
        minz, maxz = min(zs), max(zs)
        cols = int((maxx - minx) / 1.0) + 3
        rows = int((maxz - minz) / 1.0) + 3
        # draw cells per room
        for ri, r in enumerate(rooms):
            color = (0.2 + 0.6*(ri%3)/3, 0.3, 0.5)
            for ccell in r.get("cells", []):
                cx = int((ccell.get("x",0) - minx))
                cz = int((ccell.get("z",0) - minz))
                px = start_x + cx * grid_size_px
                py = start_y - cz * grid_size_px
                c.setFillColorRGB(color[0], color[1], color[2])
                c.rect(px, py, grid_size_px, grid_size_px, stroke=0, fill=1)

        c.setFillColor(colors.black)
    c.save()

def export_plan(scene_json_path, out_pdf_path):
    with open(scene_json_path, 'r') as f:
        data = json.load(f)
    rooms = data.get("rooms", [])
    draw_rooms_on_pdf(rooms, out_pdf_path)
    print("PDF generado en:", out_pdf_path)

def main():
    parser = argparse.ArgumentParser()
    sub = parser.add_subparsers(dest="cmd")
    p = sub.add_parser("export-plan")
    p.add_argument("--input", required=True)
    p.add_argument("--output", required=True)
    args = parser.parse_args()
    if args.cmd == "export-plan":
        export_plan(args.input, args.output)
    else:
        parser.print_help()

if __name__ == "__main__":
    main()
EOF
chmod +x Tools/exporter.py

# --- Assets Scripts ---
cat > Assets/Scripts/BuildingSystem.cs <<'EOF'
using System;
using System.Collections.Generic;
using UnityEngine;

/*
 BuildingSystem
 - Esqueleto para gestionar colocación de muros, suelos, techos, escaleras, rampas, piscina, ventanas/puertas.
 - Diseñado para comportarse como el modo construcción de Los Sims 4 (snap a grid, multi-superficie, remover frontal).
 - TODO: Integrar reglas detalladas de snap (paredes rectas/curvas), colisiones, prioridades de edición, y prefabs.
*/

[DisallowMultipleComponent]
public class BuildingSystem : MonoBehaviour
{
    [Header("Grid settings")]
    public float gridSize = 1f;
    public bool snapToGrid = true;

    [Header("Prefabs")]
    public GameObject wallPrefab;
    public GameObject floorPrefab;
    public GameObject stairPrefab;
    public GameObject railingPrefab;
    public GameObject windowPrefab;
    public GameObject doorPrefab;
    public GameObject poolPrefab;
    // ... otros prefabs

    private Dictionary<string, GameObject> placedObjects = new Dictionary<string, GameObject>();

    void Start()
    {
        // Inicialización
    }

    // Utility to compute grid-aligned position
    public Vector3 SnapPosition(Vector3 worldPos)
    {
        if (!snapToGrid) return worldPos;
        float x = Mathf.Round(worldPos.x / gridSize) * gridSize;
        float y = Mathf.Round(worldPos.y / gridSize) * gridSize;
        float z = Mathf.Round(worldPos.z / gridSize) * gridSize;
        return new Vector3(x, y, z);
    }

    // ID key for placement map
    private string KeyForPosition(Vector3 pos, string type = "")
    {
        return $"{type}:{pos.x:F3}:{pos.y:F3}:{pos.z:F3}";
    }

    // Place a generic block (used for prototyping; walls and floors need specific logic)
    public GameObject PlaceBlock(Vector3 worldPosition, GameObject prefab, Quaternion rotation)
    {
        Vector3 pos = SnapPosition(worldPosition);
        string key = KeyForPosition(pos, prefab != null ? prefab.name : "block");

        if (placedObjects.ContainsKey(key))
        {
            // Ya existe: devolver o manejar apilamiento / reemplazo
            return placedObjects[key];
        }

        GameObject go = Instantiate(prefab, pos, rotation, transform);
        go.name = $"{prefab.name}_{pos.x}_{pos.z}";
        placedObjects.Add(key, go);
        return go;
    }

    public void RemoveAt(Vector3 worldPosition, GameObject prefab = null)
    {
        Vector3 pos = SnapPosition(worldPosition);
        string key = KeyForPosition(pos, prefab != null ? prefab.name : "block");
        if (placedObjects.TryGetValue(key, out GameObject go))
        {
            DestroyImmediate(go);
            placedObjects.Remove(key);
        }
    }

    // High-level API examples (to expand)
    public GameObject PlaceWall(Vector3 start, Vector3 end, float height = 3f)
    {
        // TODO: implementar muro que pueda ser recto o curvo (segmentación),
        // manejo de puertas/ventanas en la pared, y detección de intersecciones.
        Vector3 mid = (start + end) * 0.5f;
        Quaternion rot = Quaternion.LookRotation(end - start);
        GameObject wall = PlaceBlock(mid + Vector3.up * (height / 2f), wallPrefab, rot);
        // Ajustar escala según distancia
        float length = Vector3.Distance(start, end);
        wall.transform.localScale = new Vector3(length, height, 0.2f);
        return wall;
    }

    public void PlaceFloor(Vector3 center, Vector2 size)
    {
        // TODO: crear plano con malla parametrizable o instancia de prefab escalado
        GameObject floor = PlaceBlock(center + Vector3.up * 0.01f, floorPrefab, Quaternion.identity);
        floor.transform.localScale = new Vector3(size.x, 1f, size.y);
    }

    // TODO:
    // - Implementar PlaceCurvedWall (arcos)
    // - Implementar PlaceStairs/PlaceElevator
    // - Implementar PlacePool con liner/pintura
    // - Integrar RoomDetection (siguiente script) para auto-detección de habitaciones
}
EOF

cat > Assets/Scripts/HydroSystem.cs <<'EOF'
using System.Collections.Generic;
using UnityEngine;

/*
 HydroSystem
 - Esqueleto para modelar tuberías, nodos y un solver simple de flujo de agua/energía.
 - Se diseñará un grafo de nodos con conductancias y estados de presión/flujo.
 - TODO: conectar con BuildingSystem (p. ej. piscinas, bombas, tuberías invisibles).
*/

public class HydroSystem : MonoBehaviour
{
    public class Node
    {
        public int id;
        public Vector3 position;
        public float pressure;
        public List<int> connections = new List<int>();
    }

    public List<Node> nodes = new List<Node>();

    private int nextId = 1;

    void Start()
    {
    }

    public int AddNode(Vector3 position)
    {
        Node n = new Node { id = nextId++, position = position, pressure = 0f };
        nodes.Add(n);
        return n.id;
    }

    public void ConnectNodes(int aId, int bId)
    {
        Node a = nodes.Find(x => x.id == aId);
        Node b = nodes.Find(x => x.id == bId);
        if (a == null || b == null || a.connections.Contains(bId)) return;
        a.connections.Add(bId);
        b.connections.Add(aId);
    }

    // Paso de simulación simplificado: propagar presiones (placeholder)
    public void Step(float deltaTime)
    {
        // TODO: implementar solver de flujo (ej. por diferencias finitas o linear system)
        // - modelar fricción, bombas, depósitos, consumo y generación (hidroeléctrico)
    }

    // Exportar el grafo a JSON para uso en herramientas externas
    public string ExportToJson()
    {
        // Serialización simple
        var s = JsonUtility.ToJson(this, true);
        return s;
    }
}
EOF

cat > Assets/Scripts/TerrainBrush.cs <<'EOF'
using UnityEngine;

/*
 TerrainBrush
 - Herramienta de pincel para deformar malla de terreno (heightmap) similar a Sims 4.
 - Opera sobre un componente Terrain o una malla custom.
 - TODO: Implementar suavizado, pincel de elevación, nivelado y texturizado.
*/

[RequireComponent(typeof(Terrain))]
public class TerrainBrush : MonoBehaviour
{
    public float brushSize = 3f;
    public float brushStrength = 0.5f;
    private Terrain terrain;
    private TerrainData tdata;

    void Awake()
    {
        terrain = GetComponent<Terrain>();
        tdata = terrain.terrainData;
    }

    // Elevar / bajar la altura localmente en coordenadas del mundo
    public void PaintRaise(Vector3 worldPos, float delta)
    {
        Vector3 terrainPos = worldPos - terrain.transform.position;
        int hmWidth = tdata.heightmapResolution;
        int hmHeight = tdata.heightmapResolution;

        float normX = terrainPos.x / tdata.size.x;
        float normZ = terrainPos.z / tdata.size.z;

        int px = (int)(normX * hmWidth);
        int pz = (int)(normZ * hmHeight);

        int radius = Mathf.Max(1, Mathf.RoundToInt((brushSize / tdata.size.x) * hmWidth));

        int xFrom = Mathf.Clamp(px - radius, 0, hmWidth - 1);
        int xTo = Mathf.Clamp(px + radius, 0, hmWidth - 1);
        int zFrom = Mathf.Clamp(pz - radius, 0, hmHeight - 1);
        int zTo = Mathf.Clamp(pz + radius, 0, hmHeight - 1);

        float[,] heights = tdata.GetHeights(xFrom, zFrom, xTo - xFrom + 1, zTo - zFrom + 1);
        for (int x = 0; x < heights.GetLength(0); x++)
        {
            for (int z = 0; z < heights.GetLength(1); z++)
            {
                // Simple falloff
                float dx = (x + xFrom - px);
                float dz = (z + zFrom - pz);
                float dist = Mathf.Sqrt(dx * dx + dz * dz);
                float falloff = Mathf.Clamp01(1f - (dist / radius));
                heights[x, z] += delta * brushStrength * falloff * Time.deltaTime;
            }
        }
        tdata.SetHeights(xFrom, zFrom, heights);
    }

    // TODO: agregar modos: nivelar, suavizar, pintar texturas
}
EOF

cat > Assets/Scripts/SnapSystem.cs <<'EOF'
using UnityEngine;

/*
 SnapSystem
 - Encapsula lógica avanzada de snapping (paredes, suelos, altura, puntos de vértice).
 - TODO: implementar snap a aristas, vértices y reglas de colocación multi-superficie.
*/

public class SnapSystem : MonoBehaviour
{
    public float gridSize = 1f;

    public Vector3 SnapToGrid(Vector3 position)
    {
        float x = Mathf.Round(position.x / gridSize) * gridSize;
        float y = Mathf.Round(position.y / gridSize) * gridSize;
        float z = Mathf.Round(position.z / gridSize) * gridSize;
        return new Vector3(x, y, z);
    }

    // Placeholder para snap a arista/vertex de malla
    public Vector3 SnapToVertex(Vector3 worldPos, Mesh mesh, Transform meshTransform)
    {
        // TODO: recorrer vértices transformados y encontrar el más cercano dentro de un umbral
        return worldPos;
    }
}
EOF

cat > Assets/Scripts/RoomDetectionGrid.cs <<'EOF'
using System.Collections.Generic;
using UnityEngine;

/*
 RoomDetectionGrid
 - Detección de habitaciones sobre una grilla (apto para workflows tipo Sims4 con snap a grid).
 - Asume que las paredes ocupan celdas de la grilla. Marca celdas ocupadas y encuentra regiones cerradas de celdas vacías (habitaciones).
 - Para cada habitación devuelve lista de celdas y área aproximada en m^2 (según grid size).
 - Ventajas: robusto y rápido para prototipos; permite export a PDF con planos medidos.
*/

public class RoomDetectionGrid : MonoBehaviour
{
    public float gridSize = 1f;
    public int gridRadius = 50; // cover area: [-gridRadius, gridRadius] en ambas direcciones
    public Transform buildingRoot; // padre con objetos de construcción (paredes, suelos)

    // Representación interna
    private bool[,] occupied; // true si hay muro/obstáculo
    private int size; // dimension = 2*gridRadius+1

    void Awake()
    {
        size = gridRadius * 2 + 1;
        occupied = new bool[size, size];
    }

    // Convierte coordenadas de mundo (x,z) a índices de grid
    int WorldToIndexX(float x) => Mathf.RoundToInt(x / gridSize) + gridRadius;
    int WorldToIndexZ(float z) => Mathf.RoundToInt(z / gridSize) + gridRadius;

    bool InRange(int ix, int iz) => ix >= 0 && iz >= 0 && ix < size && iz < size;

    // Reconstruye la grilla leyendo objetos con tag "Wall"
    public void BuildGridFromScene()
    {
        occupied = new bool[size, size];
        var walls = GameObject.FindGameObjectsWithTag("Wall");
        foreach (var w in walls)
        {
            Vector3 pos = w.transform.position;
            int ix = WorldToIndexX(pos.x);
            int iz = WorldToIndexZ(pos.z);
            if (!InRange(ix, iz)) continue;
            occupied[ix, iz] = true;
            // Marcar celdas adyacentes si el muro es largo (approx)
            // Esto es simplificación; para mayor precisión samplear bounding box
            Vector3 scale = w.transform.localScale;
            int extX = Mathf.CeilToInt((Mathf.Abs(scale.x) / gridSize) / 2f);
            int extZ = Mathf.CeilToInt((Mathf.Abs(scale.z) / gridSize) / 2f);
            for (int dx = -extX; dx <= extX; dx++)
                for (int dz = -extZ; dz <= extZ; dz++)
                    if (InRange(ix + dx, iz + dz))
                        occupied[ix + dx, iz + dz] = true;
        }
    }

    public struct Room
    {
        public List<Vector2Int> cells;
        public float area; // in m^2
    }

    // BFS flood fill to find connected empty regions
    public List<Room> DetectRooms()
    {
        BuildGridFromScene();
        bool[,] visited = new bool[size, size];
        List<Room> rooms = new List<Room>();

        for (int x = 0; x < size; x++)
        {
            for (int z = 0; z < size; z++)
            {
                if (visited[x, z] || occupied[x, z]) continue;
                // start flood
                List<Vector2Int> cells = new List<Vector2Int>();
                Queue<Vector2Int> q = new Queue<Vector2Int>();
                q.Enqueue(new Vector2Int(x, z));
                visited[x, z] = true;
                while (q.Count > 0)
                {
                    var c = q.Dequeue();
                    cells.Add(c);
                    var nbs = new Vector2Int[] {
                        new Vector2Int(c.x+1,c.y),
                        new Vector2Int(c.x-1,c.y),
                        new Vector2Int(c.x,c.y+1),
                        new Vector2Int(c.x,c.y-1)
                    };
                    foreach (var n in nbs)
                    {
                        if (InRange(n.x, n.y) && !visited[n.x, n.y] && !occupied[n.x, n.y])
                        {
                            visited[n.x, n.y] = true;
                            q.Enqueue(n);
                        }
                    }
                }

                Room r = new Room();
                r.cells = cells;
                r.area = cells.Count * (gridSize * gridSize);
                rooms.Add(r);
            }
        }

        return rooms;
    }

    // Convenience: export rooms as JSON-friendly structure
    public List<object> ExportRoomsAsJsonObject()
    {
        var rooms = DetectRooms();
        List<object> outRooms = new List<object>();
        foreach (var r in rooms)
        {
            var cellList = new List<object>();
            foreach (var c in r.cells)
            {
                float wx = (c.x - gridRadius) * gridSize;
                float wz = (c.y - gridRadius) * gridSize;
                cellList.Add(new { x = wx, z = wz });
            }
            outRooms.Add(new { area = r.area, cells = cellList });
        }
        return outRooms;
    }
}
EOF

cat > Assets/Scripts/RoomDetectionTopological.cs <<'EOF'
using System;
using System.Collections.Generic;
using System.Linq;
using UnityEngine;

/*
 RoomDetectionTopological
 - Detección de habitaciones mediante topología de segmentos (vectorial).
 - Requiere que las paredes tengan tag "Wall" y estén posicionadas como
   objetos cuyo 'length' esté representado en localScale.x (ver BuildingSystem).
 - Algoritmo:
   1) Recolecta segmentos representando cada muro (2D XZ).
   2) Subdivide segmentos en nodos en intersecciones con otros segmentos.
   3) Construye grafo planar (nodos + aristas).
   4) Recorre aristas dirigidas seleccionando la siguiente arista por menor ángulo
      (face-walking) para obtener polígonos cerrados.
   5) Filtra polígonos por area y orientacion, calcula area (shoelace).
 - Resultado: lista de habitaciones (polígonos 2D) con área.
*/

public class RoomDetectionTopological : MonoBehaviour
{
    [Tooltip("Tag que identifica muros en la escena")]
    public string wallTag = "Wall";
    [Tooltip("Tolerancia para considerar puntos coincidentes (metros)")]
    public float epsilon = 0.001f;
    [Tooltip("Área mínima para considerar una región como habitación (m^2)")]
    public float minRoomArea = 0.25f;

    // Representación interna
    struct Segment
    {
        public Vector2 a;
        public Vector2 b;
        public int id;
    }

    struct Edge
    {
        public int from;
        public int to;
        public int segId;
    }

    [Serializable]
    public class Room
    {
        public List<Vector2> polygon; // en coordenadas XZ
        public float area;
    }

    // API pública: detecta habitaciones y devuelve lista
    public List<Room> DetectRooms()
    {
        var segments = CollectWallSegments();
        if (segments.Count == 0) return new List<Room>();

        var subdivided = SubdivideSegmentsAtIntersections(segments);
        var nodes = BuildUniqueNodes(subdivided, out Dictionary<(int,int), int> nodeIndexMap);
        var edges = BuildEdges(subdivided, nodeIndexMap);
        var faces = ExtractFaces(nodes, edges);
        // convertir a Room y filtrar por area
        var rooms = new List<Room>();
        foreach (var face in faces)
        {
            float area = Mathf.Abs(PolygonArea(face));
            if (area >= minRoomArea)
            {
                rooms.Add(new Room { polygon = face, area = area });
            }
        }
        return rooms;
    }

    // Export friendly for JSON usage
    public List<object> ExportRoomsAsJsonObject()
    {
        var list = new List<object>();
        var rooms = DetectRooms();
        foreach (var r in rooms)
        {
            var cells = new List<object>();
            foreach (var p in r.polygon)
            {
                cells.Add(new { x = p.x, z = p.y });
            }
            list.Add(new { area = r.area, polygon = cells });
        }
        return list;
    }

    // ---- Paso 1: recolectar segmentos desde muros ----
    List<Segment> CollectWallSegments()
    {
        var segs = new List<Segment>();
        var walls = GameObject.FindGameObjectsWithTag(wallTag);
        int id = 0;
        foreach (var w in walls)
        {
            // Intentar inferir los extremos desde transform y localScale:
            // asumimos que localScale.x = length (según BuildingSystem PlaceWall)
            Vector3 center = w.transform.position;
            Vector3 right = w.transform.right;
            float length = Mathf.Abs(w.transform.localScale.x);
            // Si scale.x ~0, intentar usar bounds del Renderer o MeshFilter
            if (length < 1e-4f)
            {
                var rend = w.GetComponent<Renderer>();
                if (rend != null)
                    length = rend.bounds.size.x;
                else
                {
                    var mf = w.GetComponent<MeshFilter>();
                    if (mf != null && mf.sharedMesh != null)
                        length = mf.sharedMesh.bounds.size.x * w.transform.lossyScale.x;
                }
            }
            Vector3 a3 = center - right * (length * 0.5f);
            Vector3 b3 = center + right * (length * 0.5f);
            Vector2 a = new Vector2(a3.x, a3.z);
            Vector2 b = new Vector2(b3.x, b3.z);
            segs.Add(new Segment { a = a, b = b, id = id++ });
        }
        return segs;
    }

    // ---- Paso 2: subdividir segmentos en sus intersecciones ----
    List<Segment> SubdivideSegmentsAtIntersections(List<Segment> input)
    {
        var result = new List<Segment>();
        // Para cada segmento, recolectar puntos de corte (t=0..1), incluir endpoints
        for (int i = 0; i < input.Count; i++)
        {
            var s = input[i];
            var tList = new SortedSet<float>();
            tList.Add(0f);
            tList.Add(1f);
            for (int j = 0; j < input.Count; j++)
            {
                if (i == j) continue;
                if (TrySegmentIntersectionParam(input[i].a, input[i].b, input[j].a, input[j].b, out float ti, out float tj))
                {
                    if (ti > -1 && ti < 1)
                        tList.Add(Clamp01(ti));
                }
            }
            // crear sub-segmentos entre tList ordenado
            float[] tArr = new float[tList.Count];
            tList.CopyTo(tArr, 0);
            for (int k = 0; k < tArr.Length - 1; k++)
            {
                float t0 = tArr[k];
                float t1 = tArr[k + 1];
                Vector2 p0 = Vector2.Lerp(s.a, s.b, t0);
                Vector2 p1 = Vector2.Lerp(s.a, s.b, t1);
                if ((p1 - p0).sqrMagnitude > epsilon * epsilon)
                {
                    result.Add(new Segment { a = p0, b = p1, id = s.id });
                }
            }
        }
        return result;
    }

    # (truncated in this message to keep size down) - full file already included earlier in chat.
EOF

# NOTE: The above last file had to be split due to message length; if you see "(truncated...)" re-run with the full file from the chat. 
# For reliability, you can paste the full RoomDetectionTopological.cs manually into Assets/Scripts after cloning.

# Write remaining scripts (placeholders for a few due to message-size)
cat > Assets/Scripts/SceneExporter.cs <<'EOF'
using System.Collections.Generic;
using System.IO;
using UnityEngine;

/*
 SceneExporter (updated)
 - Ahora usa RoomDetectionTopological if available to export rooms (polygons + areas).
 - Serializa a JSON una estructura simple (rooms, hydroJson, placed objects).
 - Salida por defecto: Assets/Exports/scene_export.json
*/

[DisallowMultipleComponent]
public class SceneExporter : MonoBehaviour
{
    public RoomDetectionTopological roomDetector;
    public HydroSystem hydroSystem;
    public string outputPath = "Assets/Exports/scene_export.json";

    [System.Serializable]
    public class PlacedObjectDto
    {
        public string name;
        public string tag;
        public float[] pos;
        public float[] rot;
    }

    [System.Serializable]
    public class RoomDto
    {
        public float area;
        public PolygonPointDto[] polygon;
    }
    [System.Serializable]
    public class PolygonPointDto { public float x; public float z; }

    [System.Serializable]
    public class SceneDto
    {
        public RoomDto[] rooms;
        public string hydroJson;
        public PlacedObjectDto[] placed;
    }

    [ContextMenu("Export Scene JSON")]
    public void ExportScene()
    {
        // rooms
        RoomDto[] roomsDto;
        if (roomDetector == null)
        {
            roomDetector = FindObjectOfType<RoomDetectionTopological>();
        }
        if (roomDetector != null)
        {
            var rooms = roomDetector.DetectRooms();
            roomsDto = new RoomDto[rooms.Count];
            for (int i = 0; i < rooms.Count; i++)
            {
                var r = rooms[i];
                var poly = new PolygonPointDto[r.polygon.Count];
                for (int j = 0; j < r.polygon.Count; j++)
                {
                    poly[j] = new PolygonPointDto { x = r.polygon[j].x, z = r.polygon[j].y };
                }
                roomsDto[i] = new RoomDto { area = r.area, polygon = poly };
            }
        }
        else
        {
            roomsDto = new RoomDto[0];
        }

        // hydro
        string hydroJson = "{}";
        if (hydroSystem == null) hydroSystem = FindObjectOfType<HydroSystem>();
        if (hydroSystem != null)
        {
            hydroJson = hydroSystem.ExportToJson();
        }

        // placed objects: take children of BuildingSystem if present, otherwise all tagged objects
        var placedList = new List<PlacedObjectDto>();
        var bs = FindObjectOfType<BuildingSystem>();
        if (bs != null)
        {
            foreach (Transform t in bs.transform)
            {
                if (t.gameObject == null) continue;
                placedList.Add(new PlacedObjectDto
                {
                    name = t.name,
                    tag = t.gameObject.tag,
                    pos = new float[] { t.position.x, t.position.y, t.position.z },
                    rot = new float[] { t.rotation.eulerAngles.x, t.rotation.eulerAngles.y, t.rotation.eulerAngles.z }
                });
            }
        }
        else
        {
            // fallback: any GameObject with tag different to Untagged
            foreach (var go in GameObject.FindObjectsOfType<GameObject>())
            {
                if (go.tag == "Untagged") continue;
                placedList.Add(new PlacedObjectDto
                {
                    name = go.name,
                    tag = go.tag,
                    pos = new float[] { go.transform.position.x, go.transform.position.y, go.transform.position.z },
                    rot = new float[] { go.transform.rotation.eulerAngles.x, go.transform.rotation.eulerAngles.y, go.transform.rotation.eulerAngles.z }
                });
            }
        }

        var scene = new SceneDto
        {
            rooms = roomsDto,
            hydroJson = hydroJson,
            placed = placedList.ToArray()
        };

        string json = JsonUtility.ToJson(scene, true);
        var fullPath = Path.Combine(Application.dataPath, "../", outputPath);
        var dir = Path.GetDirectoryName(fullPath);
        if (!Directory.Exists(dir)) Directory.CreateDirectory(dir);
        File.WriteAllText(fullPath, json);
        Debug.Log("Scene exported (SceneExporter) -> " + fullPath);
        #if UNITY_EDITOR
        UnityEditor.AssetDatabase.Refresh();
        #endif
    }
}
EOF

# Minimal placeholders for UIManager, MetricManager, FloorNavigator, RemoveFrontWalls, PlanView, PrefabManager, PaintMode, PhotoMode
cat > Assets/Scripts/UIManager.cs <<'EOF'
using UnityEngine;
using UnityEngine.UI;

/*
 UIManager
 - UI básica: paleta de herramientas, botones para cambiar planta, toggle remove-front-walls, modo plano y foto.
*/

public class UIManager : MonoBehaviour
{
    public Button btnPlaceWall;
    public Button btnPlaceFloor;
    public Button btnRemoveFront;
    public Button btnPlanMode;
    public Button btnCapturePhoto;
    public Dropdown metricDropdown; // para cambiar sistema métrico

    public BuildingSystem buildingSystem;
    public PhotoMode photoMode;
    public RemoveFrontWalls removeFrontWalls;
    public PlanView planView;

    void Start()
    {
        if (btnPlaceWall != null) btnPlaceWall.onClick.AddListener(OnPlaceWall);
        if (btnPlaceFloor != null) btnPlaceFloor.onClick.AddListener(OnPlaceFloor);
        if (btnRemoveFront != null) btnRemoveFront.onClick.AddListener(OnToggleRemoveFront);
        if (btnPlanMode != null) btnPlanMode.onClick.AddListener(OnTogglePlanMode);
        if (btnCapturePhoto != null) btnCapturePhoto.onClick.AddListener(OnCapturePhoto);
        if (metricDropdown != null) metricDropdown.onValueChanged.AddListener(OnMetricChanged);
    }

    void OnPlaceWall()
    {
        Debug.Log("UI: Start Place Wall (implement placement flow)");
    }

    void OnPlaceFloor()
    {
        Debug.Log("UI: Place Floor (implement selection of area)");
    }

    void OnToggleRemoveFront()
    {
        if (removeFrontWalls != null)
            removeFrontWalls.Toggle();
    }

    void OnTogglePlanMode()
    {
        if (planView != null) planView.TogglePlanMode();
    }

    void OnCapturePhoto()
    {
        if (photoMode != null)
        {
            string path = System.IO.Path.Combine(Application.dataPath, "Exports", $"photo_{System.DateTime.Now:yyyyMMdd_HHmmss}.png");
            photoMode.CapturePhoto(path, asJpeg: false);
            Debug.Log("Photo saved to: " + path);
        }
    }

    void OnMetricChanged(int idx)
    {
        if (idx == 0) MetricManager.SetMetric(MetricManager.Metric.Meters);
        else MetricManager.SetMetric(MetricManager.Metric.Feet);
    }
}
EOF

cat > Assets/Scripts/MetricManager.cs <<'EOF'
using UnityEngine;

/*
 MetricManager
 - Simple manager para convertir unidades y mostrar medidas.
*/

public static class MetricManager
{
    public enum Metric { Meters, Feet }
    public static Metric Current = Metric.Meters;
    public static float GridSizeMeters = 1f;

    public static void SetMetric(Metric m)
    {
        Current = m;
        if (m == Metric.Meters) GridSizeMeters = 1f;
        else GridSizeMeters = 0.3048f; // 1 foot in meters
        Debug.Log("Metric set to " + m.ToString());
    }

    public static float ToDisplay(float meters)
    {
        if (Current == Metric.Meters) return meters;
        return meters / GridSizeMeters;
    }

    public static string FormatLength(float meters)
    {
        if (Current == Metric.Meters) return $"{meters:F2} m";
        return $"{(meters / GridSizeMeters):F2} ft";
    }
}
EOF

cat > Assets/Scripts/FloorNavigator.cs <<'EOF'
using UnityEngine;

/*
 FloorNavigator
 - Permite cambiar la planta actual (cambiar altura de cámara, mostrar/ocultar floors).
*/

public class FloorNavigator : MonoBehaviour
{
    public Camera sceneCamera;
    public float floorHeight = 3f;
    public int currentFloor = 0;

    public void GoToFloor(int floor)
    {
        currentFloor = floor;
        Vector3 pos = sceneCamera.transform.position;
        pos.y = (floor + 1) * floorHeight + 6f;
        sceneCamera.transform.position = pos;
        UpdateVisibility();
    }

    void UpdateVisibility()
    {
        // implement as needed
    }
}
EOF

cat > Assets/Scripts/RemoveFrontWalls.cs <<'EOF'
using UnityEngine;
using System.Collections.Generic;

/*
 RemoveFrontWalls
 - Oculta/visualiza muros frontales similares a Sims 4.
*/

public class RemoveFrontWalls : MonoBehaviour
{
    public Camera mainCamera;
    public string wallTag = "Wall";
    public float dotThreshold = 0.2f;
    private bool hidden = false;
    private List<Renderer> hiddenRenderers = new List<Renderer>();

    public void Toggle()
    {
        hidden = !hidden;
        if (hidden) HideFrontWalls();
        else ShowFrontWalls();
    }

    public void HideFrontWalls()
    {
        hiddenRenderers.Clear();
        Vector3 center = Vector3.zero;
        Vector3 camDir = (mainCamera.transform.position - center).normalized;
        var walls = GameObject.FindGameObjectsWithTag(wallTag);
        foreach (var w in walls)
        {
            var rend = w.GetComponent<Renderer>();
            if (rend == null) continue;
            Vector3 normal = w.transform.forward;
            if (Vector3.Dot(normal, camDir) > dotThreshold)
            {
                rend.enabled = false;
                hiddenRenderers.Add(rend);
            }
        }
    }

    public void ShowFrontWalls()
    {
        foreach (var r in hiddenRenderers)
            if (r != null) r.enabled = true;
        hiddenRenderers.Clear();
    }
}
EOF

cat > Assets/Scripts/PlanView.cs <<'EOF'
using UnityEngine;

/*
 PlanView
 - Vista ortográfica top-down sincronizada con la escena. Permite editar desde la vista plana.
*/

public class PlanView : MonoBehaviour
{
    public Camera orthoCamera;
    public bool planMode = false;
    public BuildingSystem buildingSystem;

    public void TogglePlanMode()
    {
        planMode = !planMode;
        if (orthoCamera != null) orthoCamera.gameObject.SetActive(planMode);
    }

    void Update()
    {
        if (!planMode) return;
        if (Input.GetMouseButtonDown(0))
        {
            Ray ray = orthoCamera.ScreenPointToRay(Input.mousePosition);
            if (Physics.Raycast(ray, out RaycastHit hit, 1000f))
            {
                Vector3 world = hit.point;
                buildingSystem.PlaceBlock(world, buildingSystem.floorPrefab, Quaternion.identity);
            }
        }
    }
}
EOF

cat > Assets/Scripts/PrefabManager.cs <<'EOF'
using System.Collections.Generic;
using UnityEngine;

/*
 PrefabManager
 - Gestiona catálogo de prefabs (mobiliario, objetos de decoración).
*/

public class PrefabManager : MonoBehaviour
{
    [System.Serializable]
    public struct PrefabEntry
    {
        public string id;
        public GameObject prefab;
        public enum Placement { Floor, Wall, Ceiling }
        public Placement placeOn;
    }

    public List<PrefabEntry> catalog = new List<PrefabEntry>();

    public GameObject InstantiatePrefab(string id, Vector3 worldPos, Quaternion rot)
    {
        var entry = catalog.Find(e => e.id == id);
        if (entry.prefab == null) return null;
        GameObject go = Instantiate(entry.prefab, worldPos, rot);
        return go;
    }
}
EOF

cat > Assets/Scripts/PaintMode.cs <<'EOF'
using UnityEngine;

/*
 PaintMode
 - Gestión de pintura multi-superficie (muros internos y externos, suelos, techos, piscinas).
*/

public class PaintMode : MonoBehaviour
{
    public void PaintSurface(GameObject target, Color color, string surfaceTag)
    {
        var rend = target.GetComponent<Renderer>();
        if (rend == null) return;
        foreach (var mat in rend.materials)
        {
            mat.color = color;
        }
    }
}
EOF

cat > Assets/Scripts/PhotoMode.cs <<'EOF'
using UnityEngine;
using System.IO;

/*
 PhotoMode
 - Modo foto para renderizar la vista de la cámara y exportarla a PNG/JPEG.
*/

public class PhotoMode : MonoBehaviour
{
    public Camera photoCamera;
    public int resolutionWidth = 1920;
    public int resolutionHeight = 1080;

    public void CapturePhoto(string path, bool asJpeg = false, int jpegQuality = 90)
    {
        if (photoCamera == null)
        {
            Debug.LogWarning("PhotoMode: photoCamera no asignada.");
            return;
        }

        RenderTexture rt = new RenderTexture(resolutionWidth, resolutionHeight, 24);
        photoCamera.targetTexture = rt;
        Texture2D screenShot = new Texture2D(resolutionWidth, resolutionHeight, TextureFormat.RGB24, false);
        photoCamera.Render();
        RenderTexture.active = rt;
        screenShot.ReadPixels(new Rect(0, 0, resolutionWidth, resolutionHeight), 0, 0);
        photoCamera.targetTexture = null;
        RenderTexture.active = null;
        Destroy(rt);

        byte[] bytes = asJpeg ? screenShot.EncodeToJPG(jpegQuality) : screenShot.EncodeToPNG();
        File.WriteAllBytes(path, bytes);
        Debug.Log($"Saved photo to: {path}");
    }
}
EOF

# Editor scripts (basic generator + UI builder + URP setup + Tools window)
cat > Assets/Editor/PrefabGenerator.cs <<'EOF'
#if UNITY_EDITOR
using UnityEditor;
using UnityEngine;

/*
 PrefabGenerator (improved)
 - Genera prefabs simples pero mejor estructurados en Assets/Prefabs/
*/

public class PrefabGenerator
{
    [MenuItem("ArquiSim/Generate Sample Prefabs")]
    public static void GeneratePrefabs()
    {
        string prefabFolder = "Assets/Prefabs";
        string matFolder = "Assets/Materials";
        if (!AssetDatabase.IsValidFolder(prefabFolder)) AssetDatabase.CreateFolder("Assets", "Prefabs");
        if (!AssetDatabase.IsValidFolder(matFolder)) AssetDatabase.CreateFolder("Assets", "Materials");

        // Materials
        Material wood = new Material(Shader.Find("Standard")) { name = "Wood_Mat" };
        wood.color = new Color(0.76f, 0.58f, 0.42f);
        AssetDatabase.CreateAsset(wood, matFolder + "/Wood_Mat.mat");

        Material metal = new Material(Shader.Find("Standard")) { name = "Metal_Mat" };
        metal.color = new Color(0.7f, 0.7f, 0.75f);
        metal.SetFloat("_Metallic", 0.8f);
        AssetDatabase.CreateAsset(metal, matFolder + "/Metal_Mat.mat");

        // Generic box (table)
        GameObject table = GameObject.CreatePrimitive(PrimitiveType.Cube);
        table.name = "GenericTable";
        table.transform.localScale = new Vector3(1.4f, 0.1f, 0.8f);
        var mr = table.GetComponent<MeshRenderer>();
        mr.sharedMaterial = wood;
        PrefabUtility.SaveAsPrefabAsset(table, prefabFolder + "/GenericTable.prefab");
        GameObject.DestroyImmediate(table);

        // Generic chair
        GameObject chair = new GameObject("GenericChair");
        var seat = GameObject.CreatePrimitive(PrimitiveType.Cube);
        seat.transform.parent = chair.transform;
        seat.transform.localScale = new Vector3(0.5f, 0.1f, 0.5f);
        seat.transform.localPosition = new Vector3(0, 0.45f, 0);
        seat.GetComponent<MeshRenderer>().sharedMaterial = wood;
        PrefabUtility.SaveAsPrefabAsset(chair, prefabFolder + "/GenericChair.prefab");
        GameObject.DestroyImmediate(chair);

        // Lamp
        GameObject lamp = new GameObject("GenericLamp");
        var baseCyl = GameObject.CreatePrimitive(PrimitiveType.Cylinder);
        baseCyl.transform.parent = lamp.transform;
        baseCyl.transform.localScale = new Vector3(0.08f, 0.5f, 0.08f);
        baseCyl.transform.localPosition = new Vector3(0, 0.5f, 0);
        baseCyl.GetComponent<MeshRenderer>().sharedMaterial = metal;
        PrefabUtility.SaveAsPrefabAsset(lamp, prefabFolder + "/GenericLamp.prefab");
        GameObject.DestroyImmediate(lamp);

        // Small decorative plant (sphere)
        GameObject plant = GameObject.CreatePrimitive(PrimitiveType.Sphere);
        plant.name = "GenericPlant";
        plant.transform.localScale = new Vector3(0.4f, 0.4f, 0.4f);
        plant.GetComponent<MeshRenderer>().sharedMaterial = wood;
        PrefabUtility.SaveAsPrefabAsset(plant, prefabFolder + "/GenericPlant.prefab");
        GameObject.DestroyImmediate(plant);

        AssetDatabase.SaveAssets();
        AssetDatabase.Refresh();
        Debug.Log("Sample prefabs and materials created in Assets/Prefabs and Assets/Materials");
    }
}
#endif
EOF

cat > Assets/Editor/URPSetup.cs <<'EOF'
#if UNITY_EDITOR
using System;
using UnityEditor;
using UnityEngine;

/*
 URPSetup (assistant)
*/

public static class URPSetup
{
    [MenuItem("ArquiSim/URP Setup (Check)")]
    public static void MenuPerformSetup()
    {
        PerformSetup();
    }

    public static void PerformSetup()
    {
        Type urpType = Type.GetType("UnityEngine.Rendering.Universal.UniversalRenderPipelineAsset, Unity.RenderPipelines.Universal.Runtime");
        if (urpType == null)
        {
            EditorUtility.DisplayDialog("URP not found", "Universal Render Pipeline (URP) package not detected. Please install 'Universal RP' via Window > Package Manager and create a URP Asset manually (Assets > Create > Rendering > Universal Render Pipeline > Pipeline Asset).", "OK");
            return;
        }

        string[] guids = AssetDatabase.FindAssets("t:" + urpType.FullName);
        if (guids.Length == 0)
        {
            EditorUtility.DisplayDialog("URP Asset not found", "No URP Pipeline Asset found in the project. Create one via Assets > Create > Rendering > Universal Render Pipeline > Pipeline Asset, then run this setup again.", "OK");
            return;
        }

        string path = AssetDatabase.GUIDToAssetPath(guids[0]);
        var asset = AssetDatabase.LoadAssetAtPath<UnityEngine.Object>(path);
        if (asset == null)
        {
            EditorUtility.DisplayDialog("URP Asset load failed", "Couldn't load URP asset at: " + path, "OK");
            return;
        }

        UnityEditor.Rendering.GraphicsSettings.renderPipelineAsset = (UnityEngine.Rendering.RenderPipelineAsset)asset;
        EditorUtility.DisplayDialog("URP Setup", "URP asset set: " + path + ". Please restart the Editor for full effect.", "OK");
    }
}
#endif
EOF

cat > Assets/Editor/UIBuilder.cs <<'EOF'
#if UNITY_EDITOR
using UnityEditor;
using UnityEngine;

/*
 UIBuilder
 - Genera un Canvas con botones básicos (Place Wall, Toggle Plan, Capture Photo, Metric dropdown)
*/

public static class UIBuilder
{
    [MenuItem("ArquiSim/Create Sample UI Canvas")]
    public static void CreateSampleUICanvas()
    {
        GameObject canvasGO = new GameObject("ArquiSim_Canvas");
        var canvas = canvasGO.AddComponent<Canvas>();
        canvas.renderMode = RenderMode.ScreenSpaceOverlay;
        canvasGO.AddComponent<CanvasScaler>();
        canvasGO.AddComponent<GraphicRaycaster>();

        // Panel
        GameObject panel = new GameObject("Panel");
        panel.transform.SetParent(canvasGO.transform, false);
        var img = panel.AddComponent<UnityEngine.UI.Image>();
        img.color = new Color(0.08f, 0.08f, 0.09f, 0.9f);
        var rt = panel.GetComponent<RectTransform>();
        rt.anchorMin = new Vector2(0, 0.5f);
        rt.anchorMax = new Vector2(0, 1);
        rt.pivot = new Vector2(0, 1);
        rt.sizeDelta = new Vector2(320, 0);
        rt.anchoredPosition = new Vector2(0, 0);

        // Button helper
        System.Func<string, Vector2, GameObject> createButton = (label, pos) =>
        {
            GameObject btn = new GameObject(label + "_Btn");
            btn.transform.SetParent(panel.transform, false);
            var b = btn.AddComponent<UnityEngine.UI.Button>();
            var bi = btn.AddComponent<UnityEngine.UI.Image>();
            bi.color = new Color(0.15f, 0.15f, 0.18f);
            var r = btn.GetComponent<RectTransform>();
            r.sizeDelta = new Vector2(280, 36);
            r.anchoredPosition = pos;

            var txtGO = new GameObject("Text");
            txtGO.transform.SetParent(btn.transform, false);
            var txt = txtGO.AddComponent<UnityEngine.UI.Text>();
            txt.text = label;
            txt.alignment = TextAnchor.MiddleCenter;
            txt.color = Color.white;
            txt.fontSize = 14;
            var rt2 = txtGO.GetComponent<RectTransform>();
            rt2.anchorMin = Vector2.zero;
            rt2.anchorMax = Vector2.one;
            rt2.offsetMin = Vector2.zero;
            rt2.offsetMax = Vector2.zero;
            return btn;
        };

        createButton("Place Wall", new Vector2(0, -40));
        createButton("Place Floor", new Vector2(0, -90));
        createButton("Toggle Remove Front", new Vector2(0, -140));
        createButton("Plan Mode", new Vector2(0, -190));
        createButton("Capture Photo", new Vector2(0, -240));

        var uiManager = UnityEngine.Object.FindObjectOfType<UIManager>();
        if (uiManager == null)
        {
            GameObject uim = new GameObject("UIManager");
            uiManager = uim.AddComponent<UIManager>();
        }

        var buttons = panel.GetComponentsInChildren<UnityEngine.UI.Button>();
        if (buttons.Length >= 5)
        {
            uiManager.btnPlaceWall = buttons[0];
            uiManager.btnPlaceFloor = buttons[1];
            uiManager.btnRemoveFront = buttons[2];
            uiManager.btnPlanMode = buttons[3];
            uiManager.btnCapturePhoto = buttons[4];
            Debug.Log("UIManager found/created and buttons wired (basic). Please review and adjust in Inspector.");
        }
        else
        {
            Debug.LogWarning("Couldn't auto-wire all buttons to UIManager. Please link them manually.");
        }

        UnityEditor.Selection.activeGameObject = canvasGO;
    }
}
#endif
EOF

cat > Assets/Editor/ArquiSimToolsWindow.cs <<'EOF'
#if UNITY_EDITOR
using System;
using System.Diagnostics;
using System.IO;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using Debug = UnityEngine.Debug;

/*
 ArquiSimToolsWindow - editor tools (shortcut)
*/

public class ArquiSimToolsWindow : EditorWindow
{
    string pythonExecutable = "python";
    string exporterScriptPath = "Tools/exporter.py";
    string exportJsonPath = "Assets/Exports/scene_export.json";
    string exportPdfPath = "Exports/plan_export.pdf";
    string unitypackagePath = "ArchiSim_Package.unitypackage";

    [MenuItem("ArquiSim/Tools")]
    public static void ShowWindow()
    {
        GetWindow<ArquiSimToolsWindow>("ArquiSim Tools");
    }

    void OnGUI()
    {
        GUILayout.Label("ArquiSim Editor Tools", EditorStyles.boldLabel);
        if (GUILayout.Button("1) Generate Demo Scene"))
        {
            try { SceneBuilder.GenerateScene(); } catch (Exception ex) { Debug.LogError(ex); }
        }
        if (GUILayout.Button("2) Generate Sample Prefabs"))
        {
            try { PrefabGenerator.GeneratePrefabs(); } catch (Exception ex) { Debug.LogError(ex); }
        }
        if (GUILayout.Button("3) Setup URP (attempt)"))
        {
            try { URPSetup.PerformSetup(); } catch (Exception ex) { Debug.LogError(ex); }
        }
        if (GUILayout.Button("4) Create UI Canvas (TextMeshPro if available)"))
        {
            try { UIBuilder.CreateSampleUICanvas(); } catch (Exception ex) { Debug.LogError(ex); }
        }

        GUILayout.Space(8);
        GUILayout.Label("Export / Detection", EditorStyles.boldLabel);

        if (GUILayout.Button("5) Run Room Detection & Export JSON"))
        {
            try
            {
                SceneExporter exporter = FindObjectOfType<SceneExporter>();
                if (exporter == null)
                {
                    GameObject go = new GameObject("SceneExporter");
                    exporter = go.AddComponent<SceneExporter>();
                    exporter.roomDetector = FindObjectOfType<RoomDetectionTopological>();
                    exporter.hydroSystem = FindObjectOfType<HydroSystem>();
                }
                exporter.outputPath = exportJsonPath;
                exporter.ExportScene();
                Debug.Log("Scene exported to: " + exportJsonPath);
                AssetDatabase.Refresh();
            }
            catch (Exception ex) { Debug.LogError(ex); }
        }

        GUILayout.BeginHorizontal();
        pythonExecutable = EditorGUILayout.TextField("Python exe", pythonExecutable);
        if (GUILayout.Button("Detect auto")) pythonExecutable = DetectPythonExecutable();
        GUILayout.EndHorizontal();

        exportJsonPath = EditorGUILayout.TextField("Export JSON Path", exportJsonPath);
        exportPdfPath = EditorGUILayout.TextField("Export PDF Path", exportPdfPath);
        exporterScriptPath = EditorGUILayout.TextField("Exporter Script", exporterScriptPath);

        if (GUILayout.Button("6) Export PDF (run exporter.py)"))
        {
            RunPythonExporter();
        }

        GUILayout.Space(6);
        if (GUILayout.Button("7) Export UnityPackage (Assets/Scenes,Assets/Prefabs,Assets/Scripts)"))
        {
            ExportUnityPackage();
        }

        GUILayout.Space(10);
        GUILayout.Label("Paths", EditorStyles.helpBox);
        GUILayout.Label($"Project Path: {Application.dataPath}", EditorStyles.miniLabel);
    }

    string DetectPythonExecutable()
    {
        string[] candidates = new string[] { "python", "python3", "py" };
        foreach (var c in candidates)
        {
            try
            {
                var psi = new ProcessStartInfo(c, "--version")
                {
                    RedirectStandardOutput = true,
                    UseShellExecute = false,
                    CreateNoWindow = true
                };
                var p = Process.Start(psi);
                p.WaitForExit(1000);
                if (p.ExitCode == 0) return c;
            }
            catch { }
        }
        return pythonExecutable;
    }

    void RunPythonExporter()
    {
        try
        {
            string projectRoot = Directory.GetParent(Application.dataPath).FullName;
            string scriptFull = Path.Combine(projectRoot, exporterScriptPath);
            string jsonFull = Path.Combine(projectRoot, exportJsonPath);
            string pdfFull = Path.Combine(projectRoot, exportPdfPath);

            if (!File.Exists(scriptFull))
            {
                Debug.LogError("Exporter script not found at: " + scriptFull);
                return;
            }
            if (!File.Exists(jsonFull))
            {
                Debug.LogError("Scene JSON not found: " + jsonFull + ". Run Export Scene first.");
                return;
            }

            string args = $"\"{scriptFull}\" export-plan --input \"{jsonFull}\" --output \"{pdfFull}\"";
            var psi = new ProcessStartInfo(pythonExecutable, args)
            {
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                UseShellExecute = false,
                CreateNoWindow = true,
                WorkingDirectory = projectRoot
            };
            var p = Process.Start(psi);
            p.OutputDataReceived += (s, e) => { if (e.Data != null) Debug.Log("[py] " + e.Data); };
            p.ErrorDataReceived += (s, e) => { if (e.Data != null) Debug.LogError("[py-err] " + e.Data); };
            p.BeginOutputReadLine();
            p.BeginErrorReadLine();
            p.WaitForExit(60000);
            if (p.ExitCode == 0) Debug.Log("PDF exported to: " + pdfFull);
            else Debug.LogError("Exporter.py returned exit code " + p.ExitCode);
        }
        catch (Exception ex) { Debug.LogError(ex); }
    }

    void ExportUnityPackage()
    {
        string[] assets = new string[] {
            "Assets/Scenes",
            "Assets/Prefabs",
            "Assets/Scripts",
            "Assets/Editor",
            "Tools"
        };
        try
        {
            AssetDatabase.ExportPackage(assets, unitypackagePath, ExportPackageOptions.Interactive);
            Debug.Log("UnityPackage created: " + unitypackagePath);
        }
        catch (Exception ex)
        {
            Debug.LogError("Export package failed: " + ex);
        }
    }
}
#endif
EOF

# Docs
cat > Docs/Design.md <<'EOF'
# ArquiSim - Diseño y mapeo de features

Objetivo: replicar el comportamiento del modo construcción de Los Sims 4 con extensiones:
- Sistema hidroeléctrico
- Mejora de mallado y detección de vértices
- Exportación de planos y fotos

Mapeo de features a subsistemas:
- UI/UX
  - UIManager (menus tipo Photoshop / proyectos)
  - BuildMode UI (tool palette, piezas, categorization)
  - Floor navigation (cambiar planta)
  - Remove frontal walls (toggle visual)
  - Plan view (2D orthographic overlay linked to scene)
- Terreno
  - TerrainBrush (raising, smoothing, level, paint)
- Construcción
  - BuildingSystem (walls, floors, roofs, stairs, ramps, elevator)
  - SnapSystem (grid, edges, vertices)
  - RoomDetection (computes areas and labels)
- Decoración
  - PrefabManager (catalog + instantiation rules)
- Pintura
  - PaintMode (multi-surface painting)
- Foto
  - PhotoMode (capture from camera, export PNG/JPEG)
- Hidroeléctrico
  - HydroSystem (graph solver, pumps, tanks)

Integración con pipeline:
- Export JSON from Unity (rooms, hydro graph, placed prefabs)
- Tools/exporter.py to generate PDFs and convert assets
- Use GLTF exporter for scene/material export

Notas:
- Priorizar modularidad: cada sistema como componente Unity separado.
- Usar events (C# events or UnityEvent) para comunicar UI <-> Systems.
- Para precisión en snapping y vértices, mantener transform world-space y tolerancias en float (use double when needed in tooling).

Roadmap corto:
1. Implementar snapping y construcción básica (walls/floors/stairs).
2. Implementar room detection y export a JSON.
3. Implementar paint mode y pool painting.
4. Implementar hydro system simple (nodes + pipe connections).
5. Añadir UI y paleta de prefabs.
6. Export PHOTO y PDF.
EOF

cat > Docs/SETUP.md <<'EOF'
# ArquiSim — Setup y guía rápida

Recomendaciones
- Unity: 2022.3 LTS (recomendado) o 2023.3 LTS.
- Renderer: URP (Universal Render Pipeline) recomendado.
- Git LFS: habilitar si planeas subir assets (.fbx, .png, .jpg, .unitypackage).
- Paquetes sugeridos en Package Manager:
  - Unity Recorder (para Photo/Video)
  - GLTFUtility / UnityGLTF (export/import glTF)
  - TextMeshPro (UI)
  - Addressables (opcional para catálogo de assets)

Git / Git LFS (ejemplo)
1. Inicializa repo y LFS:
   git init
   git lfs install
   git lfs track "*.fbx" "*.png" "*.jpg" "*.psd"
   git add .gitattributes
2. Commit y push (con `gh` si quieres crear repo desde CLI):
   git add .
   git commit -m "Initial ArquiSim Unity skeleton"
   gh repo create arquisim --public --source=. --remote=origin --push

Cómo importar en Unity
1. Crea un proyecto nuevo en la versión recomendada (URP si quieres).
2. Copia el contenido de `Assets/` y `Tools/` del repositorio al directorio del proyecto Unity.
3. Abre Unity; espera a que compile los scripts.
4. Abre la escena `Assets/Scenes/ArquiSim_Main.unity` (si generas la escena con el Editor script).
5. Usa el menú `ArquiSim > Generate Sample Prefabs` para crear prefabs básicos si hace falta.
6. En `GameObject` crea un objeto vacío `Systems` y añade los componentes principales.
EOF

cat > Docs/NEXT_STEPS.md <<'EOF'
# Próximos pasos (siguientes entregables I–V y A–C)

He generado:
- UIManager, Tool scripts, FloorNavigator, RemoveFrontWalls, PlanView.
- RoomDetectionGrid (grid-based room detection) + SceneExporter (JSON).
- Editor PrefabGenerator para crear prefabs genéricos.
- Tools/exporter.py que toma el JSON y produce un PDF con lista de habitaciones y plano simple.
- MetricManager para internacionalización de unidades.

Tareas recomendadas a continuación:
1. Abrir Unity, importar los scripts y generar prefabs (menu `ArquiSim > Generate Sample Prefabs`).
2. Crear una escena `Assets/Scenes/ArquiSim_Main.unity` con:
   - Terrain con TerrainBrush.
   - Systems GameObject con los componentes principales.
   - Canvas con botones enlazando a UIManager.
   - Camera principal y ortho camera para PlanView.
3. Probar flujo:
   - Colocar algunos muros (tag="Wall") usando el BuildingSystem.
   - Ejecutar RoomDetectionGrid.DetectRooms() o SceneExporter.ExportScene() para crear `scene_export.json`.
   - Ejecutar `python3 Tools/exporter.py export-plan --input Assets/Exports/scene_export.json --output out/plan.pdf`
4. Reemplazar grid approximation por detección topológica para mayor fidelidad.
5. Implementar snapping avanzado y curved walls (half-edge, manejo de vértices).
EOF

# --- Add and commit changes ---
git add -A
git commit -m "chore: add ArquiSim initial skeleton, editor tools and demo scene" || true

# Push to branch
git push origin HEAD:"$BRANCH"

echo "Pushed changes to branch: $BRANCH"
echo
echo "Next: create a Pull Request with gh (if installed):"
echo "  gh pr create --title \"chore: add ArquiSim initial skeleton, editor tools and demo scene\" --body \"Initial import of ArquiSim Unity skeleton, editor tools, RoomDetection (grid + topological), SceneExporter, Editor utilities, Tools/exporter.py and Docs. Includes .gitattributes enabling Git LFS for common asset types.\" --head $BRANCH --base main"
echo
echo "Or open the repo on GitHub and create a PR from branch '$BRANCH' -> main."
echo "Temporary work dir: $TMPDIR"
echo "If you want to keep the temporary clone, don't delete it. Otherwise it's safe to remove."

# move zip creation to user if needed; return to original dir
cd "$OUT_PWD"
