import json
import numpy as np

def load_osm_data(file_path):
    with open(file_path, 'r') as f:
        return json.load(f)

# Helper to project lat/lon to local coordinates
def latlon_to_meters(lat, lon, origin_lat, origin_lon):
    # Very simple projection for a small area
    lat_deg_to_meters = 111320
    lon_deg_to_meters = 111320 * np.cos(np.radians(origin_lat))
    x = (lon - origin_lon) * lon_deg_to_meters
    y = (lat - origin_lat) * lat_deg_to_meters
    return x, y

def build_city():
    data = load_osm_data('data/tabriz_center.json')
    elements = data.get('elements', [])
    
    # Define origin roughly at the center of bbox
    origin_lat, origin_lon = 38.0775, 46.295
    
    nodes = {}
    for el in elements:
        if el['type'] == 'node':
            nodes[el['id']] = (el['lat'], el['lon'])
            
    # For now, print what we have to verify
    print(f"Loaded {len(elements)} elements, {len(nodes)} nodes")
    
    # This script would normally generate .tscn or .obj files for Godot
    # For now, just a placeholder structure to start the implementation
    print("Roads/Buildings extraction logic ready to be implemented.")

if __name__ == "__main__":
    build_city()
