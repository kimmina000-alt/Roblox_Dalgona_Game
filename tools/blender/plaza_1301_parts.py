@asset
def P01_Test(a):
    a.box("Cement", (0, 0, 0.25), (4, 4, 0.5), bevel=0.05)
    a.lathe("PumpGreen", [(0.4, 0), (0.4, 2), (0.6, 2.4)], (0, 0, 0.5))
    a.rod("Iron", (0, 0, 2.5), (2, 0, 3.5), 0.08)
