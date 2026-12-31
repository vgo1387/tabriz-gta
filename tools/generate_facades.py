import os
from PIL import Image, ImageDraw

# Texture settings
TILE_SIZE = 512
WINDOWS_X = 4
WINDOWS_Y = 4

def create_texture(name, wall_color, window_color, shop_front=False):
    img = Image.new('RGB', (TILE_SIZE, TILE_SIZE), wall_color)
    draw = ImageDraw.Draw(img)
    
    # 1.5m wide, 2m tall per window.
    # In the game, uv scale 1.0 = ~3m (based on the original code's facade approach).
    # Let's target the grid to tile every ~3 meters.
    
    cell_w = TILE_SIZE // WINDOWS_X
    cell_h = TILE_SIZE // WINDOWS_Y
    
    for rx in range(WINDOWS_X):
        for ry in range(WINDOWS_Y):
            is_shop = shop_front and ry == (WINDOWS_Y - 1)
            
            # Padding
            pad_x = cell_w // 6
            pad_y = cell_h // 6
            
            x0 = rx * cell_w + pad_x
            y0 = ry * cell_h + pad_y
            w = cell_w - 2 * pad_x
            h = cell_h - 2 * pad_y
            
            if is_shop:
                # Larger window for shop
                h = cell_h - pad_y
            
            # Draw frame
            draw.rectangle([x0, y0, x0 + w, y0 + h], fill=window_color, outline=(100, 100, 100), width=4)
            
            # Divider for shop
            if is_shop:
                draw.line([x0 + w // 2, y0, x0 + w // 2, y0 + h], fill=(100, 100, 100), width=4)

    img.save(f"facade_{name}.png")

# Colors
wall_c = (200, 190, 180)
win_c = (40, 50, 80)
shop_win_c = (20, 20, 25)

create_texture("concrete", (180, 180, 180), win_c, True)
create_texture("brick", (160, 100, 80), win_c, True)
create_texture("glass", (100, 120, 150), shop_win_c, True)

print("Textures generated.")
