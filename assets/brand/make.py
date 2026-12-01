# Generates the MuscleX logo SVGs: two crossed dumbbells forming an X.
LIME, INK = "#C6F432", "#0E0F0C"

def dumbbell(fill, gap=None):
    # Horizontal dumbbell centred on (0,0) in a 1024 design space.
    stroke = f' stroke="{gap}" stroke-width="30" paint-order="stroke"' if gap else ''
    parts = [
        f'<rect x="-262" y="-36" width="524" height="72" rx="36"{stroke}/>',
        '<rect x="-330" y="-150" width="78" height="300" rx="30"/>',
        '<rect x="252" y="-150" width="78" height="300" rx="30"/>',
        '<rect x="-392" y="-108" width="56" height="216" rx="24"/>',
        '<rect x="336" y="-108" width="56" height="216" rx="24"/>',
    ]
    return f'<g fill="{fill}">' + ''.join(parts) + '</g>'

def mark(fill, scale=1.0, gap=None):
    return (f'<g transform="translate(512 512) scale({scale})">'
            f'<g transform="rotate(-45)">{dumbbell(fill)}</g>'
            f'<g transform="rotate(45)">{dumbbell(fill, gap)}</g></g>')

def svg(body, bg=None, rounded=False):
    back = ''
    if bg:
        back = f'<rect width="1024" height="1024" rx="{230 if rounded else 0}" fill="{bg}"/>'
        back += f'<rect width="1024" height="1024" rx="{230 if rounded else 0}" fill="url(#glow)"/>'
    defs = ('<defs><radialGradient id="glow" cx="0.85" cy="0.1" r="0.9">'
            f'<stop offset="0" stop-color="{LIME}" stop-opacity="0.22"/><stop offset="1" stop-color="{LIME}" stop-opacity="0"/>'
            '</radialGradient></defs>')
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">{defs}{back}{body}</svg>'

files = {
    # Full app icon (iOS, web, legacy Android): dark square, lime mark.
    'icon.svg': svg(mark(LIME, 0.92, INK), bg=INK),
    # Rounded version for previews and the README.
    'logo.svg': svg(mark(LIME, 0.92, INK), bg=INK, rounded=True),
    # Android adaptive foreground: the generator adds a 16% inset, keeping it in the safe zone.
    'icon_foreground.svg': svg(mark(LIME, 0.92, INK)),
    # Android 13+ themed icon, and the notification icon: white silhouette.
    'icon_monochrome.svg': svg(mark('#FFFFFF', 0.92)),
    'notification.svg': svg(mark('#FFFFFF', 1.18)),
    # Splash: mark on transparent (background colour comes from the splash config).
    'splash.svg': svg(mark(LIME, 1.0, INK)),
    # Android 12+ splash icon: shown inside a circle, so it needs extra padding.
    'splash_android12.svg': svg(mark(LIME, 0.6, INK)),
}
for name, s in files.items():
    open(name, 'w').write(s)
print('\n'.join(files))
