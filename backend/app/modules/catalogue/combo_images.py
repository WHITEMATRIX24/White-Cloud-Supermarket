"""Compose approved images without inventing product packaging or changing inventory."""
from io import BytesIO
from math import ceil
from PIL import Image, ImageChops

SIZE = 1000


def compose(images: list[bytes], layout: str = "auto") -> bytes:
    if not 2 <= len(images) <= 6 or layout not in {"auto","row","grid"}:
        raise ValueError("Choose 2 to 6 images and a supported layout")
    canvas = Image.new("RGB", (SIZE,SIZE), "white")
    n=len(images)
    columns=n if layout=="row" else min(n,3 if n>=3 else 2)
    if layout=="grid":
        columns=2 if n<=4 else 3
    rows=ceil(n/columns)
    margin=42
    gap=16
    width=(SIZE-2*margin-(columns-1)*gap)//columns
    height=(SIZE-2*margin-(rows-1)*gap)//rows
    for index,raw in enumerate(images):
        with Image.open(BytesIO(raw),formats=["WEBP"]) as source:
            if source.width>4096 or source.height>4096:
                raise ValueError("Invalid source dimensions")
            pic=source.convert("RGB")
            # Trim only nearly white outer margins. Do not erase backgrounds or alter labels.
            difference=ImageChops.difference(pic,Image.new("RGB",pic.size,"white")).convert("L")
            bounds=difference.point(lambda p: 255 if p>12 else 0).getbbox()
            if bounds:
                pic=pic.crop((max(0,bounds[0]-4),max(0,bounds[1]-4),min(pic.width,bounds[2]+4),min(pic.height,bounds[3]+4)))
            pic.thumbnail((width,height),Image.Resampling.LANCZOS)
            row,col=divmod(index,columns)
            count=min(columns,n-row*columns)
            row_width=count*width+(count-1)*gap
            x=(SIZE-row_width)//2+col*(width+gap)+(width-pic.width)//2
            y=margin+row*(height+gap)+(height-pic.height)//2
            canvas.paste(pic,(x,y))
    output=BytesIO()
    canvas.save(output,format="WEBP",quality=90,method=4)
    return output.getvalue()
