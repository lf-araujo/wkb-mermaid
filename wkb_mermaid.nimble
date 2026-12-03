# wkb-mermaid: Mermaid diagrams in org src blocks. Not linked into the editor:
# this fetches and builds the nimaid command-line tool (into the nimble bin
# folder) when the package is installed.

version       = "0.1.0"
author        = "Luis F. Araujo"
description   = "Mermaid diagrams in org src blocks, drawn by nimaid"
license       = "MIT"

requires "nim >= 2.0.0"
requires "https://github.com/lf-araujo/nimaid#pathdiagram"   # nimaid + pathDiagram (SEM)
