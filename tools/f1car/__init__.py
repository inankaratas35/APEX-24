"""The APEX 24 car, one module per part.  Each module's build(car) adds its own objects, so
a part can be reworked without touching the others."""
from . import (airbox, antennas, beam_wing, brake_ducts, brakes, cockpit_trim, diffuser, driver, engine_cover, exhaust, floor,
               front_endplates, front_wing, halo, mirrors, monocoque, nose, rain_light, rear_wing, rim, shark_fin, sidepods,
               steering_wheel, suspension, tyre, wheel_nut)

PARTS = [nose, front_wing, front_endplates, monocoque, halo, cockpit_trim, steering_wheel, driver, sidepods, mirrors, engine_cover,
         shark_fin, airbox, floor, diffuser, rear_wing, beam_wing, exhaust, rain_light, antennas, suspension, brake_ducts, brakes,
         rim, wheel_nut, tyre]
