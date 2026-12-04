# Fedora-DvD-Authoring
This is a simple DVD authoring script for Fedora. Most GUI applications on Fedora are slow to update and break compatibility between updates. This script takes a video file and srt and produces a video_ts folder for use with K3B which appears to be the most robust burning tool. Automated burning from command line will be added as an option shortly. This will be updated for compatibility of future Fedora releases.
To use: 
'''
sudo dnf install ffmpeg dvdauthor dejavu-sans-fonts
'''
If any srt files are included, add them to the base directory. Video_TS output will be found here.
