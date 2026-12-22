#!/usr/bin/env python3
"""Loads every table once and lists the kinds of material they use (assets/shaders.json), so the
game can get the graphics chip ready for all of them at power-on. Run it again after adding a
table or toys. Needs a screen (or xvfb-run):
    xvfb-run -a python3 tools/find_shaders.py /path/to/Godot"""
import os, subprocess, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.exit(subprocess.call([sys.argv[1], "--path", ROOT, "--rendering-driver", "opengl3", "--audio-driver", "Dummy", "--",
    "--windowed", "--table=0", "--loadtest", "--noprep", "--shaderlist=" + os.path.join(ROOT, "assets", "shaders.json")]))
