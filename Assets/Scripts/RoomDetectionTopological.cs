// File: Assets/Scripts/RoomDetectionTopological.cs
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
        var edges = BuildEdges(subdivided, nodeIndexMap, out List<Vector2> nodeList);
        var faces = ExtractFaces(nodeList, edges);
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

    // ---- Paso 3: construir lista de nodos únicos ----
    List<Vector2> BuildUniqueNodes(List<Segment> segs, out Dictionary<(int,int), int> nodeIndexMap)
    {
        nodeIndexMap = new Dictionary<(int,int), int>();
        var nodes = new List<Vector2>();
        foreach (var s in segs)
        {
            int ia = AddNodeUnique(nodes, s.a);
            int ib = AddNodeUnique(nodes, s.b);
            nodeIndexMap[(ia, ib)] = ia;
            nodeIndexMap[(ib, ia)] = ib;
        }
        return nodes;
    }

    int AddNodeUnique(List<Vector2> nodes, Vector2 p)
    {
        for (int i = 0; i < nodes.Count; i++)
        {
            if ((nodes[i] - p).sqrMagnitude <= epsilon * epsilon) return i;
        }
        nodes.Add(p);
        return nodes.Count - 1;
    }

    // ---- Paso 4: construir aristas (nodos ordenados sobre segmentos) ----
    List<Edge> BuildEdges(List<Segment> segs, Dictionary<(int,int), int> dummy, out List<Vector2> outNodes)
    {
        // Recreate nodes and edges mapping robustly
        var nodesList = new List<Vector2>();
        var indexMap = new Dictionary<string, int>(StringComparer.Ordinal);
        Func<Vector2, int> idxOf = (Vector2 p) =>
        {
            string k = $"{p.x:F6},{p.y:F6}";
            if (indexMap.TryGetValue(k, out int v)) return v;
            int nid = nodesList.Count;
            nodesList.Add(p);
            indexMap[k] = nid;
            return nid;
        };

        var edges = new List<Edge>();
        foreach (var s in segs)
        {
            int ia = idxOf(s.a);
            int ib = idxOf(s.b);
            if (ia == ib) continue;
            if (!edges.Exists(e => e.from == ia && e.to == ib))
                edges.Add(new Edge { from = ia, to = ib, segId = s.id });
            if (!edges.Exists(e => e.from == ib && e.to == ia))
                edges.Add(new Edge { from = ib, to = ia, segId = s.id });
        }

        outNodes = nodesList;
        return edges;
    }

    // ---- Paso 5: extraer caras (face-walking) ----
    List<List<Vector2>> ExtractFaces(List<Vector2> nodes, List<Edge> edges)
    {
        var nodeList = nodes;
        if (nodeList == null || nodeList.Count == 0)
        {
            Debug.LogWarning("ExtractFaces: node list empty.");
            return new List<List<Vector2>>();
        }

        // Build adjacency: for each node, get outgoing edges with direction vectors
        var adjacency = new Dictionary<int, List<(int to, Vector2 dir)>>();
        foreach (var e in edges)
        {
            Vector2 fromP = nodeList[e.from];
            Vector2 toP = nodeList[e.to];
            Vector2 dir = (toP - fromP).normalized;
            if (!adjacency.ContainsKey(e.from)) adjacency[e.from] = new List<(int, Vector2)>();
            adjacency[e.from].Add((e.to, dir));
        }

        // sort adjacency by angle (CCW)
        foreach (var kv in adjacency)
        {
            kv.Value.Sort((x, y) => {
                float ax = Mathf.Atan2(x.dir.y, x.dir.x);
                float ay = Mathf.Atan2(y.dir.y, y.dir.x);
                return ax.CompareTo(ay);
            });
        }

        var used = new HashSet<(int from, int to)>();
        var faces = new List<List<Vector2>>();
        foreach (var startKvp in adjacency)
        {
            int start = startKvp.Key;
            foreach (var e in startKvp.Value)
            {
                int currentFrom = start;
                int currentTo = e.to;
                if (used.Contains((currentFrom, currentTo))) continue;

                var faceIndices = new List<int>();
                faceIndices.Add(currentFrom);
                int prev = currentFrom;
                int cur = currentTo;

                int guard = 0;
                while (guard++ < 10000)
                {
                    used.Add((prev, cur));
                    faceIndices.Add(cur);

                    if (!adjacency.ContainsKey(cur)) break;

                    Vector2 incoming = (nodeList[cur] - nodeList[prev]).normalized;
                    var outs = adjacency[cur];
                    float incomingAngle = Mathf.Atan2(incoming.y, incoming.x);
                    float bestDelta = float.MaxValue;
                    int bestNext = -1;
                    foreach (var o in outs)
                    {
                        float ang = Mathf.Atan2(o.dir.y, o.dir.x);
                        float delta = ang - incomingAngle;
                        while (delta <= -Mathf.PI) delta += 2 * Mathf.PI;
                        while (delta > Mathf.PI) delta -= 2 * Mathf.PI;
                        if (delta <= 0) delta += 2 * Mathf.PI;
                        if (delta < bestDelta)
                        {
                            bestDelta = delta;
                            bestNext = o.to;
                        }
                    }

                    if (bestNext == -1) break;
                    prev = cur;
                    cur = bestNext;

                    if (cur == start) break;
                    if (faceIndices.Count > nodes.Count * 2) break;
                }

                var poly = new List<Vector2>();
                foreach (var idx in faceIndices)
                    poly.Add(nodeList[idx]);

                if (poly.Count >= 3)
                {
                    float area = Mathf.Abs(PolygonArea(poly));
                    if (area > epsilon)
                    {
                        if (PolygonArea(poly) < 0) poly.Reverse();
                        if (!faces.Exists(f => PolygonsEqual(f, poly, epsilon)))
                            faces.Add(poly);
                    }
                }
            }
        }

        return faces;
    }

    // --- helpers ---
    static float Clamp01(float v) => v < 0f ? 0f : (v > 1f ? 1f : v);

    // compute parametric intersection between segment AB and CD
    static bool TrySegmentIntersectionParam(Vector2 A, Vector2 B, Vector2 C, Vector2 D, out float tAB, out float tCD)
    {
        tAB = -1; tCD = -1;
        Vector2 r = B - A;
        Vector2 s = D - C;
        float rxs = Cross(r, s);
        Vector2 diff = C - A;
        if (Mathf.Abs(rxs) < 1e-9f)
        {
            // parallel or collinear
            return false;
        }
        tAB = Cross(diff, s) / rxs;
        tCD = Cross(diff, r) / rxs;
        if (tAB >= -1e-6f && tAB <= 1f + 1e-6f && tCD >= -1e-6f && tCD <= 1f + 1e-6f)
            return true;
        return false;
    }

    static float Cross(Vector2 a, Vector2 b) => a.x * b.y - a.y * b.x;

    static float PolygonArea(List<Vector2> poly)
    {
        int n = poly.Count;
        float a = 0f;
        for (int i = 0; i < n; i++)
        {
            Vector2 p = poly[i];
            Vector2 q = poly[(i + 1) % n];
            a += p.x * q.y - q.x * p.y;
        }
        return a * 0.5f;
    }

    static bool PolygonsEqual(List<Vector2> a, List<Vector2> b, float eps)
    {
        if (a.Count != b.Count) return false;
        int n = a.Count;
        for (int shift = 0; shift < n; shift++)
        {
            bool ok = true;
            for (int i = 0; i < n; i++)
            {
                if ((a[i] - b[(i + shift) % n]).sqrMagnitude > eps * eps) { ok = false; break; }
            }
            if (ok) return true;
            ok = true;
            for (int i = 0; i < n; i++)
            {
                if ((a[i] - b[(shift - i + n) % n]).sqrMagnitude > eps * eps) { ok = false; break; }
            }
            if (ok) return true;
        }
        return false;
    }
}
