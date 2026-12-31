"""Estrae sentieri e ostacoli OSM in celle indipendenti z13 per la Campania."""
import collections
import gzip
import json
import math
import struct
from pathlib import Path

import osmium
import shapely as geo

ROOT = Path(__file__).resolve().parents[1]
PBF = ROOT / 'tool/cache/sud.osm.pbf'
N = 8192
cells = collections.defaultdict(lambda: [[], []])


def region():
    areas = []
    for _, _, _, rings in json.loads((ROOT / 'assets/comuni.json').read_text()):
        for ring in rings:
            x = y = 0
            coords = []
            for dy, dx in zip(ring[::2], ring[1::2]):
                x += dx
                y += dy
                coords.append((x / 1e4, y / 1e4))
            if len(coords) >= 3:
                areas.append(geo.Polygon(coords).buffer(0))
    # Il margine assorbe la semplificazione dei confini comunali.
    return geo.union_all(areas).buffer(.001).simplify(.0001)


def tile(x, y):
    return (int((x + 180) * N / 360),
            int((1 - math.asinh(math.tan(math.radians(y))) / math.pi) * N / 2))


def lat(j):
    return math.degrees(math.atan(math.sinh(math.pi * (1 - 2 * j / N))))


def access(tags):
    for key in ('motorcycle', 'motor_vehicle', 'vehicle', 'access'):
        if (value := tags.get(key)):
            if value in ('yes', 'permissive', 'designated'):
                return ''
            return key + '=' + value
    return ''


def lines(shape):
    if shape.geom_type == 'LineString':
        if shape.length:
            yield shape
    elif hasattr(shape, 'geoms'):
        for part in shape.geoms:
            yield from lines(part)


def add_way(way):
    if way.tags['highway'] == 'footway' and way.tags.get('motorcycle') not in ('yes','permissive','designated'):
        return
    if any(not n.location.valid() for n in way.nodes):
        return
    coords = [(n.lon, n.lat) for n in way.nodes]
    if len(coords) < 2:
        return
    line = geo.LineString(coords)
    if not area.intersects(line):
        return
    if not area.contains(line):
        line = line.intersection(area)
    tags = way.tags
    kind = tags['highway']
    restriction = access(tags)
    if any(k + ':conditional' in tags for k in ('motorcycle','motor_vehicle','vehicle','access')):
        restriction = restriction or 'conditional'
    surface = tags.get('surface', '')
    for part in lines(line):
        west, south, east, north = part.bounds
        x0, y0 = tile(west, north)
        x1, y1 = tile(east, south)
        for x in range(x0, x1+1):
            for y in range(y0, y1+1):
                clipped = part if (x0,y0)==(x1,y1) else geo.clip_by_rect(
                    part, x*360/N-180, lat(y+1), (x+1)*360/N-180, lat(y))
                for segment in lines(clipped):
                    points = []
                    for lon, latitude in segment.coords:
                        pair = [round(latitude*1e6), round(lon*1e6)]
                        if points[-2:] != pair:
                            points.extend(pair)
                    if len(points) >= 4:
                        cells[x,y][0].append([way.id,kind,restriction,surface,points])


def write(timestamp):
    index = {}
    payload = bytearray()
    for (x,y), data in sorted(cells.items()):
        blob = gzip.compress(json.dumps(data,separators=(',',':')).encode(),mtime=0)
        index[f'13/{x}/{y}'] = [len(payload),len(blob)]
        payload.extend(blob)
    header = json.dumps(dict(timestamp=timestamp, cells=index,
        copyright='© OpenStreetMap contributors, ODbL 1.0, https://www.openstreetmap.org/copyright'),
        separators=(',',':')).encode()
    (ROOT / 'assets/osm.bin').write_bytes(struct.pack('<I', len(header))+header+payload)
    print(timestamp,len(cells),'celle',sum(len(v[0]) for v in cells.values()),'tratti',
          sum(len(v[1]) for v in cells.values()),'ostacoli e guadi',len(payload),'byte')


if __name__ == '__main__':
    area = region()
    geo.prepare(area)
    source = osmium.FileProcessor(str(PBF)).with_locations('sparse_mem_array')
    selected = source.with_filter(osmium.filter.KeyFilter('highway','barrier','ford'))
    for obj in selected:
        if obj.is_way() and obj.tags.get('highway') in ('track','path','bridleway','footway'):
            if obj.tags.get('area') != 'yes' and obj.tags.get('footway') not in ('sidewalk','crossing'):
                add_way(obj)
        elif obj.is_node():
            kind = obj.tags.get('barrier')
            if obj.tags.get('ford') in ('yes','stepping_stones') or obj.tags.get('highway')=='ford':
                kind = 'ford'
            if kind in ('gate','lift_gate','swing_gate','bollard','chain','block','ford','cycle_barrier','stile','kissing_gate'):
                x,y = obj.location.lon,obj.location.lat
                if geo.contains_xy(area,x,y):
                    cells[tile(x,y)][1].append([round(y*1e6),round(x*1e6),kind,access(obj.tags)])
    write(source.header.get('osmosis_replication_timestamp'))
