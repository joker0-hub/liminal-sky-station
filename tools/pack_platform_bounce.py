"""Pack the raw Cycles irradiance and visibility samples. No colour transform on import."""
import sys
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, median_filter

folder=Path(sys.argv[1])
light=np.load(folder/'bounce.npy')
visibility=np.load(folder/'contact.npy')[:,:,0]
# Filter rare bright paths before resampling. Keep the contact pass sharp.
light=np.minimum(light,3*median_filter(light,size=(3,3,1))+.024)
light=gaussian_filter(light,(1.42,1.42,0))
ao=gaussian_filter(visibility,.58)
packed=np.dstack([np.sqrt(light/.25),ao])
print('Encoded bounce:',np.percentile(light,[1,50,95,99.9]),'visibility:',np.percentile(ao,[1,10,50,99]))
out=Path(__file__).resolve().parents[1]/'assets/textures/platform-bounce.png'
Image.fromarray(np.uint8(np.clip(packed,0,1)*255+.5)).save(out,optimize=True)
