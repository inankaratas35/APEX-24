"""The rear rain lamp on the crash structure."""


def build(car):
    led = car.part("led", bevel=0.006)
    led.box((0, 0.352, 2.405), (0.110, 0.072, 0.030))
    carbon = car.part("body_carbon", bevel=0.006)
    carbon.box((0, 0.352, 2.374), (0.142, 0.096, 0.038))
