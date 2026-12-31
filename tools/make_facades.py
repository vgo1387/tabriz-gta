import numpy as np
from PIL import Image, ImageDraw

def create_facade(filename, color_base, color_win, rows=4, cols=4):
    width, height = 512, 512
    img = Image.new('RGB', (width, height), color_base)
    draw = ImageDraw.Draw(img)
    
    win_w = width // cols
    win_h = height // rows
    padding = 10
    
    for r in range(rows):
        for c in range(cols):
            draw.rectangle([
                c * win_w + padding, r * win_h + padding,
                (c + 1) * win_w - padding, (r + 1) * win_h - padding
            ], fill=color_win)
            
    # Ground floor band
    draw.rectangle([0, height - 60, width, height], fill=(40, 30, 20))
    
    img.save(filename)
    print(f"Created {filename}")

create_facade('facade_concrete.png', (180, 180, 180), (100, 100, 120))
create_facade('facade_brick.png', (150, 80, 60), (40, 30, 20))
create_facade('facade_glass.png', (100, 120, 150), (200, 220, 255))
