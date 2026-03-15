set shell := ["bash", "-uc"]

# Sources:
# [0]: Just Recipe Parameters
# https://just.systems/man/en/recipe-parameters.html

# Default action when calling just file.
default:
  just --list

# Flatcar butane to ignition.
flatcar-ignite ignition="flatcar.ign":
    butane --pretty < flatcar.bu > {{ignition}}.ign

# Custom butane file to custom ignition.
custom butane ignition:
    butane --pretty < {{butane}}.bu > {{ignition}}.ign
