#!/usr/bin/env bash
set -euo pipefail
S="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"; E="$S/scripts/sift-pilot.sh"
T="$(mktemp -d "${TMPDIR:-/tmp}/sift-pilot-safety.XXXXXX")"; trap 'rm -rf "$T"' EXIT
T="$(cd -P "$T" && pwd -P)"
B="$T/bundle"; D="$T/descriptor.json"; R="$T/receipts"; A="$T/artifacts"; mkdir -p "$B" "$R" "$A" "$T/bin" "$T/python-runtime"; chmod 700 "$A"
ln -s /opt/homebrew/bin/python3.11 "$T/python-runtime/python3.11"
ln -s python3.11 "$T/python-runtime/python3"
ln -s python3.11 "$T/python-runtime/python"
C="$T/calls"; export SIFT_PILOT_FORBIDDEN_CALLS="$C" PATH="$T/bin:$T/python-runtime:$PATH"
for x in docker gcloud kubectl terraform openssl; do printf '%s\n' '#!/bin/sh' 'printf "%s %s\n" "$(basename "$0")" "$*" >> "$SIFT_PILOT_FORBIDDEN_CALLS"' 'exit 97' > "$T/bin/$x"; chmod +x "$T/bin/$x"; done
export SIFT_TEMPLATE_B64='eyJkZXNjcmlwdG9yX3NoYTI1NiI6Ijc4M2QzY2ZlMzZjNTg3N2UzNjA2M2JmYjAwM2RjZWE5YWQ0MDU2MmY1MDJjYzhmZjJmNDMwODc1OTJkZDIyMjYiLCJwaGFzZSI6InJlbmRlciIsInJlc291cmNlcyI6W3siYXBpVmVyc2lvbiI6InYxIiwia2luZCI6IlBvZCIsIm1ldGFkYXRhIjp7Im5hbWUiOiJzaWZ0LXRyaWFsIn0sInNwZWMiOnsiYWN0aXZlRGVhZGxpbmVTZWNvbmRzIjo1NDAwLCJhdXRvbW91bnRTZXJ2aWNlQWNjb3VudFRva2VuIjpmYWxzZSwiY29udGFpbmVycyI6W3siYXJncyI6WyJzZXJ2ZSIsIi0taG9zdCIsIjAuMC4wLjAiLCItLXBvcnQiLCI3MzgwIiwiLS1ncnBjLXBvcnQiLCI0MzE3IiwiLS1kYXRhLWRpciIsIi92YXIvbGliL3NpZnQiLCItLWxvZy1sZXZlbCIsIndhcm4iXSwiY29tbWFuZCI6WyIvdXNyL2xvY2FsL2Jpbi9zaWZ0Il0sImVudiI6W3sibmFtZSI6IlNJRlRfQVVUSCIsInZhbHVlIjoicmVxdWlyZWQifSx7Im5hbWUiOiJTSUZUX1RPS0VOX1JFR0lTVFJZX0ZJTEUiLCJ2YWx1ZSI6Ii9jcmVkZW50aWFscy9yZWdpc3RyeSJ9LHsibmFtZSI6IlNJRlRfQ09OVFJPTF9QUk9KRUNUUyIsInZhbHVlIjoic2lmdC1waWxvdC03ODNkM2NmZTM2YzU4NzdlIn0seyJuYW1lIjoiU0lGVF9XRUJIT09LX1NFQ1JFVF9ESVJFQ1RPUlkiLCJ2YWx1ZSI6Ii9jcmVkZW50aWFscyJ9LHsibmFtZSI6IlNJRlRfV0VCSE9PS19BTExPV0VEX0hPU1RTIiwidmFsdWUiOiJsb2NhbGhvc3QifSx7Im5hbWUiOiJTU0xfQ0VSVF9GSUxFIiwidmFsdWUiOiIvY3JlZGVudGlhbHMvcHVibGljX2NhIn0seyJuYW1lIjoiU0lGVF9UT0tFTiIsInZhbHVlRnJvbSI6eyJzZWNyZXRLZXlSZWYiOnsia2V5IjoidG9rZW4iLCJuYW1lIjoidHJpYWwtY3JlZGVudGlhbHMifX19XSwiaW1hZ2UiOiJhc2lhLWVhc3QxLWRvY2tlci5wa2cuZGV2L2F4aW9tLTUwMjYwNy9jb3VyaWVyL3NpZnQtcGlsb3QtYTYwNWFlMy0yMDI2MTAwM0BzaGEyNTY6ZGZlZjc2ZGNhMzQ5NmZlNjcxYjk0MjYwOTk4Yzc3M2ZkMTg3NTY4Mjc2NzQ1NTBlNGRmMzRkZjE1ZDU3N2IxNSIsImltYWdlUHVsbFBvbGljeSI6IklmTm90UHJlc2VudCIsIm5hbWUiOiJzZXJ2ZXIiLCJyZWFkaW5lc3NQcm9iZSI6eyJodHRwR2V0Ijp7InBhdGgiOiIvcmVhZHl6IiwicG9ydCI6NzM4MH0sInBlcmlvZFNlY29uZHMiOjIsInRpbWVvdXRTZWNvbmRzIjoxfSwicmVzb3VyY2VzIjp7ImxpbWl0cyI6eyJjcHUiOiIxMDAwbSIsImVwaGVtZXJhbC1zdG9yYWdlIjoiMkdpIiwibWVtb3J5IjoiMkdpIn0sInJlcXVlc3RzIjp7ImNwdSI6IjI1MG0iLCJlcGhlbWVyYWwtc3RvcmFnZSI6IjUxMk1pIiwibWVtb3J5IjoiNTEyTWkifX0sInNlY3VyaXR5Q29udGV4dCI6eyJhbGxvd1ByaXZpbGVnZUVzY2FsYXRpb24iOmZhbHNlLCJjYXBhYmlsaXRpZXMiOnsiZHJvcCI6WyJBTEwiXX0sInJlYWRPbmx5Um9vdEZpbGVzeXN0ZW0iOnRydWUsInJ1bkFzR3JvdXAiOjY1NTMyLCJydW5Bc05vblJvb3QiOnRydWUsInJ1bkFzVXNlciI6NjU1MzJ9LCJ2b2x1bWVNb3VudHMiOlt7Im1vdW50UGF0aCI6Ii92YXIvbGliL3NpZnQiLCJuYW1lIjoiZGF0YSIsInJlYWRPbmx5IjpmYWxzZX0seyJtb3VudFBhdGgiOiIvY3JlZGVudGlhbHMiLCJuYW1lIjoiY3JlZGVudGlhbHMiLCJyZWFkT25seSI6dHJ1ZX0seyJtb3VudFBhdGgiOiIvdG1wIiwibmFtZSI6InRtcCIsInJlYWRPbmx5IjpmYWxzZX1dfSx7ImNvbW1hbmQiOlsicHl0aG9uMyIsIi11IiwiLWMiLCJpbXBvcnQganNvbixzaHV0aWwsc3lzLHRpbWVcbmZyb20gcGF0aGxpYiBpbXBvcnQgUGF0aFxuc3lzLnBhdGguaW5zZXJ0KDAsJy9vcHQvc2lmdC1waWxvdCcpXG5mcm9tIGNvbW1vbiBpbXBvcnQgc291cmNlX3NjcmlwdHNcbnN5cy5wYXRoLmluc2VydCgwLHN0cihzb3VyY2Vfc2NyaXB0cygnL3JlY2VpdmVyL3NvdXJjZScpKSlcbnNodXRpbC5jb3B5ZmlsZSgnL2NyZWRlbnRpYWxzL2tleScsJy9yZWNlaXZlci9rZXkucGVtJylcbnNodXRpbC5jb3B5ZmlsZSgnL2NyZWRlbnRpYWxzL2xlYWYnLCcvcmVjZWl2ZXIvc2VydmVyLnBlbScpXG5QYXRoKCcvcmVjZWl2ZXIvdG9rZW4nKS53cml0ZV90ZXh0KGpzb24ubG9hZHMoUGF0aCgnL2NyZWRlbnRpYWxzL3BpbG90Lmpzb24nKS5yZWFkX3RleHQoKSlbJ2JlYXJlcl90b2tlbiddKVxuZnJvbSBwaWxvdF9yZWNlaXZlciBpbXBvcnQgc2VydmVyXG5zZXJ2ZXIoJy9yZWNlaXZlcicsNDQzLGhvc3Q9JzEyNy4wLjAuMScpLnNlcnZlX2ZvcmV2ZXIoKVxuIl0sImVudiI6W3sibmFtZSI6IlBZVEhPTkRPTlRXUklURUJZVEVDT0RFIiwidmFsdWUiOiIxIn1dLCJpbWFnZSI6ImFzaWEtZWFzdDEtZG9ja2VyLnBrZy5kZXYvYXhpb20tNTAyNjA3L2NvdXJpZXIvc2lmdC1hY2NlcHRhbmNlLXJ1bm5lckBzaGEyNTY6ODY0NDI0MjVkNzU3NGFiYjc2ZDAwMDA1NDk2ZTE3Mjg1N2RkNzhiMTQyN2Y4MzM3YmUxZDE1ZTFlYTdmNmM3NCIsImltYWdlUHVsbFBvbGljeSI6IklmTm90UHJlc2VudCIsIm5hbWUiOiJyZWNlaXZlciIsInJlc291cmNlcyI6eyJsaW1pdHMiOnsiY3B1IjoiMTAwbSIsImVwaGVtZXJhbC1zdG9yYWdlIjoiMzJNaSIsIm1lbW9yeSI6IjEyOE1pIn0sInJlcXVlc3RzIjp7ImNwdSI6IjI1bSIsImVwaGVtZXJhbC1zdG9yYWdlIjoiMTZNaSIsIm1lbW9yeSI6IjY0TWkifX0sInNlY3VyaXR5Q29udGV4dCI6eyJhbGxvd1ByaXZpbGVnZUVzY2FsYXRpb24iOmZhbHNlLCJjYXBhYmlsaXRpZXMiOnsiZHJvcCI6WyJBTEwiXX0sInJlYWRPbmx5Um9vdEZpbGVzeXN0ZW0iOnRydWUsInJ1bkFzR3JvdXAiOjY1NTMyLCJydW5Bc05vblJvb3QiOnRydWUsInJ1bkFzVXNlciI6NjU1MzJ9LCJzdGFydHVwUHJvYmUiOnsiZXhlYyI6eyJjb21tYW5kIjpbInB5dGhvbjMiLCItYyIsImltcG9ydCBodHRwLmNsaWVudCxzc2w7Yz1odHRwLmNsaWVudC5IVFRQU0Nvbm5lY3Rpb24oJ2xvY2FsaG9zdCcsNDQzLHRpbWVvdXQ9MSxjb250ZXh0PXNzbC5jcmVhdGVfZGVmYXVsdF9jb250ZXh0KGNhZmlsZT0nL2NyZWRlbnRpYWxzL3B1YmxpY19jYScpKTtjLnJlcXVlc3QoJ0dFVCcsJy9yZWFkeXonKTtyPWMuZ2V0cmVzcG9uc2UoKTthc3NlcnQgci5zdGF0dXM9PTIwMCJdfSwiZmFpbHVyZVRocmVzaG9sZCI6NDUsInBlcmlvZFNlY29uZHMiOjJ9LCJ2b2x1bWVNb3VudHMiOlt7Im1vdW50UGF0aCI6Ii9yZWNlaXZlciIsIm5hbWUiOiJyZWNlaXZlciIsInJlYWRPbmx5IjpmYWxzZX0seyJtb3VudFBhdGgiOiIvb3B0L3NpZnQtcGlsb3QiLCJuYW1lIjoiYnVuZGxlIiwicmVhZE9ubHkiOnRydWV9LHsibW91bnRQYXRoIjoiL2NyZWRlbnRpYWxzIiwibmFtZSI6ImNyZWRlbnRpYWxzIiwicmVhZE9ubHkiOnRydWV9XX0seyJjb21tYW5kIjpbInB5dGhvbjMiLCItdSIsIi1jIiwiaW1wb3J0IHRpbWU7ZnJvbSBwYXRobGliIGltcG9ydCBQYXRoO1BhdGgoJy93b3JrL2NvbnRyb2wnKS5ta2Rpcihtb2RlPTBvNzAwLGV4aXN0X29rPVRydWUpO3RpbWUuc2xlZXAoNTQwMCkiXSwiZW52IjpbeyJuYW1lIjoiUFlUSE9ORE9OVFdSSVRFQllURUNPREUiLCJ2YWx1ZSI6IjEifSx7Im5hbWUiOiJUUklBTF9QUk9KRUNUIiwidmFsdWUiOiJzaWZ0LXBpbG90LTc4M2QzY2ZlMzZjNTg3N2UifSx7Im5hbWUiOiJQT0RfVUlEIiwidmFsdWVGcm9tIjp7ImZpZWxkUmVmIjp7ImZpZWxkUGF0aCI6Im1ldGFkYXRhLnVpZCJ9fX0seyJuYW1lIjoiUE9EX05BTUVTUEFDRSIsInZhbHVlRnJvbSI6eyJmaWVsZFJlZiI6eyJmaWVsZFBhdGgiOiJtZXRhZGF0YS5uYW1lc3BhY2UifX19LHsibmFtZSI6Ik5PREVfTkFNRSIsInZhbHVlRnJvbSI6eyJmaWVsZFJlZiI6eyJmaWVsZFBhdGgiOiJzcGVjLm5vZGVOYW1lIn19fV0sImltYWdlIjoiYXNpYS1lYXN0MS1kb2NrZXIucGtnLmRldi9heGlvbS01MDI2MDcvY291cmllci9zaWZ0LWFjY2VwdGFuY2UtcnVubmVyQHNoYTI1Njo4NjQ0MjQyNWQ3NTc0YWJiNzZkMDAwMDU0OTZlMTcyODU3ZGQ3OGIxNDI3ZjgzMzdiZTFkMTVlMWVhN2Y2Yzc0IiwiaW1hZ2VQdWxsUG9saWN5IjoiSWZOb3RQcmVzZW50IiwibmFtZSI6ImNvbnRyb2wtaGVscGVyIiwicmVzb3VyY2VzIjp7ImxpbWl0cyI6eyJjcHUiOiIzMDBtIiwiZXBoZW1lcmFsLXN0b3JhZ2UiOiIxR2kiLCJtZW1vcnkiOiI1MTJNaSJ9LCJyZXF1ZXN0cyI6eyJjcHUiOiIxMDBtIiwiZXBoZW1lcmFsLXN0b3JhZ2UiOiIyNTZNaSIsIm1lbW9yeSI6IjI1Nk1pIn19LCJzZWN1cml0eUNvbnRleHQiOnsiYWxsb3dQcml2aWxlZ2VFc2NhbGF0aW9uIjpmYWxzZSwiY2FwYWJpbGl0aWVzIjp7ImRyb3AiOlsiQUxMIl19LCJyZWFkT25seVJvb3RGaWxlc3lzdGVtIjp0cnVlLCJydW5Bc0dyb3VwIjo2NTUzMiwicnVuQXNOb25Sb290Ijp0cnVlLCJydW5Bc1VzZXIiOjY1NTMyfSwidm9sdW1lTW91bnRzIjpbeyJtb3VudFBhdGgiOiIvd29yayIsIm5hbWUiOiJ3b3JrIiwicmVhZE9ubHkiOmZhbHNlfSx7Im1vdW50UGF0aCI6Ii9yZWNlaXZlciIsIm5hbWUiOiJyZWNlaXZlciIsInJlYWRPbmx5IjpmYWxzZX0seyJtb3VudFBhdGgiOiIvb3B0L3NpZnQtcGlsb3QiLCJuYW1lIjoiYnVuZGxlIiwicmVhZE9ubHkiOnRydWV9LHsibW91bnRQYXRoIjoiL2NyZWRlbnRpYWxzIiwibmFtZSI6ImNyZWRlbnRpYWxzIiwicmVhZE9ubHkiOnRydWV9LHsibW91bnRQYXRoIjoiL3RtcCIsIm5hbWUiOiJ0bXAiLCJyZWFkT25seSI6ZmFsc2V9XX1dLCJyZXN0YXJ0UG9saWN5IjoiQWx3YXlzIiwic2VjdXJpdHlDb250ZXh0Ijp7ImZzR3JvdXAiOjY1NTMyLCJydW5Bc0dyb3VwIjo2NTUzMiwicnVuQXNVc2VyIjo2NTUzMiwic2VjY29tcFByb2ZpbGUiOnsidHlwZSI6IlJ1bnRpbWVEZWZhdWx0In0sInN5c2N0bHMiOlt7Im5hbWUiOiJuZXQuaXB2NC5pcF91bnByaXZpbGVnZWRfcG9ydF9zdGFydCIsInZhbHVlIjoiMCJ9XX0sInNoYXJlUHJvY2Vzc05hbWVzcGFjZSI6dHJ1ZSwidGVybWluYXRpb25HcmFjZVBlcmlvZFNlY29uZHMiOjI1LCJ2b2x1bWVzIjpbeyJlbXB0eURpciI6eyJzaXplTGltaXQiOiIxR2kifSwibmFtZSI6IndvcmsifSx7ImVtcHR5RGlyIjp7InNpemVMaW1pdCI6IjJHaSJ9LCJuYW1lIjoiZGF0YSJ9LHsiZW1wdHlEaXIiOnsic2l6ZUxpbWl0IjoiMTZNaSJ9LCJuYW1lIjoicmVjZWl2ZXIifSx7ImVtcHR5RGlyIjp7Im1lZGl1bSI6Ik1lbW9yeSIsInNpemVMaW1pdCI6IjE2TWkifSwibmFtZSI6InRtcCJ9LHsiY29uZmlnTWFwIjp7ImRlZmF1bHRNb2RlIjoyOTIsIm5hbWUiOiJwaWxvdC1idW5kbGUifSwibmFtZSI6ImJ1bmRsZSJ9LHsibmFtZSI6ImNyZWRlbnRpYWxzIiwic2VjcmV0Ijp7ImRlZmF1bHRNb2RlIjoyODgsIml0ZW1zIjpbeyJrZXkiOiJhZG1pbiIsInBhdGgiOiJhZG1pbiJ9LHsia2V5IjoiY29sbGVjdG9yIiwicGF0aCI6ImNvbGxlY3RvciJ9LHsia2V5IjoidG9rZW4iLCJwYXRoIjoidG9rZW4ifSx7ImtleSI6InJlZ2lzdHJ5IiwicGF0aCI6InJlZ2lzdHJ5In0seyJrZXkiOiJwdWJsaWNfY2EiLCJwYXRoIjoicHVibGljX2NhIn0seyJrZXkiOiJsZWFmIiwicGF0aCI6ImxlYWYifSx7ImtleSI6ImtleSIsInBhdGgiOiJrZXkifSx7ImtleSI6IndlYmhvb2tfdG9rZW4iLCJwYXRoIjoicGlsb3QuanNvbiJ9XSwic2VjcmV0TmFtZSI6InRyaWFsLWNyZWRlbnRpYWxzIn19XX19LHsiYXBpVmVyc2lvbiI6InYxIiwia2luZCI6IlJlc291cmNlUXVvdGEiLCJtZXRhZGF0YSI6eyJuYW1lIjoicGlsb3QtcXVvdGEifSwic3BlYyI6eyJoYXJkIjp7ImxpbWl0cy5jcHUiOiIxNTAwbSIsImxpbWl0cy5lcGhlbWVyYWwtc3RvcmFnZSI6IjRHaSIsImxpbWl0cy5tZW1vcnkiOiIzR2kiLCJwb2RzIjoiMSIsInJlcXVlc3RzLmNwdSI6IjUwMG0iLCJyZXF1ZXN0cy5lcGhlbWVyYWwtc3RvcmFnZSI6IjFHaSIsInJlcXVlc3RzLm1lbW9yeSI6IjFHaSJ9fX0seyJhcGlWZXJzaW9uIjoibmV0d29ya2luZy5rOHMuaW8vdjEiLCJraW5kIjoiTmV0d29ya1BvbGljeSIsIm1ldGFkYXRhIjp7Im5hbWUiOiJwaWxvdC1kZW55LWFsbCJ9LCJzcGVjIjp7ImVncmVzcyI6W10sImluZ3Jlc3MiOltdLCJwb2RTZWxlY3RvciI6e30sInBvbGljeVR5cGVzIjpbIkluZ3Jlc3MiLCJFZ3Jlc3MiXX19XSwicmVzdGFydF90YXJnZXQiOnsiYWNrX3BhdGgiOiIvd29yay9jb250cm9sL2Fjay5qc29uIiwiaGVscGVyX2NvbnRhaW5lciI6ImNvbnRyb2wtaGVscGVyIiwiaGVscGVyX3BhdGgiOiIvb3B0L3NpZnQtcGlsb3Qvc2VydmVyLWNvbnRyb2wucHkiLCJoZWxwZXJfc2hhMjU2IjoiNDg1NmQzM2ViOGFmOGQxOGNlZjgzMGExZDVmNTMyNTg1MmIyMGQxZGZlZDE2Y2I2OThiZDBkNWEzNTIzMjNiNiIsInBvZCI6InNpZnQtdHJpYWwiLCJyZXF1ZXN0X3BhdGgiOiIvd29yay9jb250cm9sL3JlcXVlc3QuanNvbiIsInNlcnZlcl9jb250YWluZXIiOiJzZXJ2ZXIifSwicnVubmVyX3RhcmdldCI6eyJjb250YWluZXIiOiJjb250cm9sLWhlbHBlciIsInBvZCI6InNpZnQtdHJpYWwifSwic2NoZW1hIjoiZmFiZXJsaW5lLmF3LnNpZnQtcGlsb3QucmVuZGVyLW91dHB1dC52MSJ9Cg==' 
python3 - "$B" "$D" <<'PY'
import base64,hashlib,json,os,pathlib,sys
b=pathlib.Path(sys.argv[1]); dpath=pathlib.Path(sys.argv[2]); sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
render='''#!/usr/bin/env python3
import argparse,copy,json,os
p=argparse.ArgumentParser();p.add_argument('--input');p.add_argument('--output');a=p.parse_args()
MUTATION=None
t=json.loads(base64.b64decode(os.environ['SIFT_TEMPLATE_B64'])); i=json.load(open(a.input)); o=copy.deepcopy(t); o['descriptor_sha256']=i['descriptor_sha256']; r=i['resources']; o['resources'][0]['metadata']['name']=r['pod']; o['resources'][1]['metadata']['name']=r['resource_quota']; o['resources'][2]['metadata']['name']=r['network_policy']; o['resources'][0]['spec']['containers'][0]['image']=i['main_image']; o['resources'][0]['spec']['containers'][1]['image']=i['auxiliary_image']; o['resources'][0]['spec']['containers'][2]['image']=i['auxiliary_image']; o['resources'][0]['spec']['volumes'][4]['configMap']['name']=r['bundle_config_map']; o['restart_target']['pod']=r['pod']; o['runner_target']['pod']=r['pod'];
pod=o['resources'][0]
if MUTATION=='host_network': pod['spec']['hostNetwork']=True
if MUTATION=='missing_seccomp': pod['spec']['securityContext'].pop('seccompProfile',None)
if MUTATION=='receiver_privilege': pod['spec']['containers'][1]['securityContext']['allowPrivilegeEscalation']=True
if MUTATION=='helper_privilege': pod['spec']['containers'][2]['securityContext']['allowPrivilegeEscalation']=True
if MUTATION=='missing_resources': pod['spec']['containers'][1].pop('resources',None)
if MUTATION=='quota_zero': o['resources'][1]['spec']['hard']['pods']='0'
if MUTATION=='np_egress': o['resources'][2]['spec']['egress']=[{}]
json.dump(o,open(a.output,'w'),separators=(',',':'))
'''

render=render.replace("import argparse,copy,json,os", "import argparse,base64,copy,json,os")
template_bytes=base64.b64decode(os.environ['SIFT_TEMPLATE_B64'])
assert hashlib.sha256(template_bytes).hexdigest() == '2f3e9fbf13942e92cd34fec7bf4597e03fb5c42459d101b2a54028f343eb2435'
embedded_template=base64.b64encode(template_bytes).decode('ascii')
render=render.replace("t=json.loads(base64.b64decode(os.environ['SIFT_TEMPLATE_B64']))", "t=json.loads(base64.b64decode("+repr(embedded_template)+"))")
(b/"render.py").write_text(render);(b/"server-control.py").write_text("print('helper')\n");(b/"common.py").write_text("def source_scripts(path):return path\n")
(b/"run.py").write_text("synthetic run.py\n")
(b/"source.tgz").write_text("synthetic source.tgz\n")
verify_program=r'''#!/usr/bin/env python3
import argparse,gzip,hashlib,json,os,pathlib,re,sys,tarfile,io
CHECKS=('complete_data','histograms','full_identities','native_collector_replay','error_recurrence','saved_queries','mute','https_retry_recovery','oracle_actual_writes','collector_manage_put_403','cross_project_get_403','container_restarts')
def reject(): raise SystemExit(65)
if len(sys.argv)!=5 or sys.argv[1]!='--input' or sys.argv[3]!='--output': reject()
inp=pathlib.Path(sys.argv[2]); out=pathlib.Path(sys.argv[4])
if not inp.is_absolute() or not out.is_absolute() or inp.parent!=out.parent or inp.name!='.verify-input.json' or out.name!='.verify-output.json': reject()
try: value=json.loads(inp.read_text())
except Exception: reject()
if not isinstance(value,dict) or set(value)!={'schema','phase','descriptor_sha256','artifact_dir','artifact_index_sha256','expected_items','source_commit','main_image_digest'}: reject()
if value.get('schema')!='faberline.aw.sift-pilot.verify-input.v1' or value.get('phase')!='verify' or type(value.get('expected_items')) is not int or value['expected_items']!=180000: reject()
if not re.fullmatch(r'[0-9a-f]{64}',str(value.get('descriptor_sha256'))) or not re.fullmatch(r'[0-9a-f]{40}',str(value.get('source_commit'))) or not re.fullmatch(r'sha256:[0-9a-f]{64}',str(value.get('main_image_digest'))) or not re.fullmatch(r'[0-9a-f]{64}',str(value.get('artifact_index_sha256'))): reject()
art=pathlib.Path(value['artifact_dir'])
if not art.is_absolute() or not art.is_dir() or art.is_symlink(): reject()
try:
 raw=(art/'artifact-index.json').read_bytes(); index=json.loads(raw); packet=(art/'evidence.tar.gz').read_bytes()
 if hashlib.sha256(raw).hexdigest()!=value['artifact_index_sha256'] or set(index)!={'schema','descriptor_sha256','source_commit','main_image_digest','files'} or index.get('schema')!='faberline.aw.sift-pilot.artifact-index.v1' or index.get('descriptor_sha256')!=value['descriptor_sha256'] or index.get('source_commit')!=value['source_commit'] or index.get('main_image_digest')!=value['main_image_digest'] or len(index.get('files',[]))!=1: reject()
 row=index['files'][0]
 if row!={'relative_path':'evidence.tar.gz','sha256':hashlib.sha256(packet).hexdigest(),'bytes':len(packet)}: reject()
 with tarfile.open(fileobj=io.BytesIO(gzip.decompress(packet)),mode='r:') as archive:
  manifest=json.loads(archive.extractfile('manifest.json').read()); marker=json.loads(archive.extractfile('source.jsonl').readline())
 if manifest.get('descriptor_sha256')!=value['descriptor_sha256'] or manifest.get('source_commit')!=value['source_commit'] or manifest.get('main_image_digest')!=value['main_image_digest']: reject()
 mode=marker.get('synthetic_verifier_case')
 if mode not in ('valid','verifier_nonzero','verifier_missing_output','verifier_oversize','malformed_json','duplicate_json_key','nonfinite_json','wrong_schema','wrong_phase','wrong_descriptor','wrong_source','wrong_image','wrong_item_count','checks_missing','checks_extra','checks_not_object','check_failed'): reject()
except SystemExit: raise
except Exception: reject()
trace={'argv':sys.argv,'input_sha256':hashlib.sha256(inp.read_bytes()).hexdigest(),'descriptor_sha256':value['descriptor_sha256'],'mode':mode,'program_sha256':hashlib.sha256(pathlib.Path(__file__).read_bytes()).hexdigest()}
trace_path=inp.parent/'.qa-verify-trace.jsonl'; fd=os.open(trace_path,os.O_WRONLY|os.O_CREAT|os.O_APPEND,0o600)
with os.fdopen(fd,'ab') as f: f.write((json.dumps(trace,sort_keys=True,separators=(',',':'))+'\n').encode())
if mode=='verifier_nonzero': raise SystemExit(17)
if mode=='verifier_missing_output': raise SystemExit(0)
result={'schema':'faberline.sift-pilot.verify-output.v1','phase':'verify','descriptor_sha256':value['descriptor_sha256'],'source_commit':value['source_commit'],'main_image_digest':value['main_image_digest'],'observed_items':180000,'checks':{name:'passed' for name in CHECKS}}
if mode=='verifier_oversize': result['padding']='x'*70000
elif mode=='wrong_schema': result['schema']='faberline.invalid'
elif mode=='wrong_phase': result['phase']='run'
elif mode=='wrong_descriptor': result['descriptor_sha256']='0'*64
elif mode=='wrong_source': result['source_commit']='0'*40
elif mode=='wrong_image': result['main_image_digest']='sha256:'+'0'*64
elif mode=='wrong_item_count': result['observed_items']=179999
elif mode=='checks_missing': result['checks'].pop('complete_data')
elif mode=='checks_extra': result['checks']['extra']='passed'
elif mode=='checks_not_object': result['checks']=[]
elif mode=='check_failed': result['checks']['histograms']='failed'
fd=os.open(out,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600)
with os.fdopen(fd,'wb') as f:
 if mode=='malformed_json': f.write(b'{')
 elif mode=='duplicate_json_key': f.write(b'{"schema":"faberline.sift-pilot.verify-output.v1","schema":"duplicate"}')
 elif mode=='nonfinite_json': f.write(b'{"observed_items":NaN}')
 else: f.write((json.dumps(result,sort_keys=True,separators=(',',':'))+'\n').encode())
'''
(b/"verify.py").write_text(verify_program); (b/"verify.py").chmod(0o600)
fs=[{"relative_path":n,"sha256":sha(b/n)} for n in ("common.py","render.py","run.py","server-control.py","source.tgz","verify.py")]
(b/"bundle-metadata.json").write_text(json.dumps({"schema":"faberline.sift-pilot.bundle-metadata.v1","files":fs},separators=(",",":"))+"\n")
aux="asia-east1-docker.pkg.dev/axiom-502607/courier/sift-acceptance-runner@sha256:86442425d7574abb76d00005496e172857dd78b1427f8337be1d15e1ea7f6c74"
d={"schema":"faberline.aw.sift-pilot-descriptor.v1","request_sha256":"ca3dd1eb6804d6bd8981f748c7ff9f67ac6df71ec51dfea382511b5e4f2f351c","source_commit":"a605ae3eb16d41c3259ea247fef25788bfba4e3a","run_id":"qapositive01","target":{"project_id":"axiom-502607","cluster":"axiom-operator-acceptance","zone":"asia-east1-a"},"trial":{"items_per_second":100,"load_seconds":1800,"expected_items":180000,"max_cloud_seconds":5400,"container_restarts":2,"restart_seconds":[0,900],"cost_cap_usd":10},"image":{"repository":"asia-east1-docker.pkg.dev/axiom-502607/courier/sift-pilot","digest":"sha256:dfef76dca3496fe671b94260998c773fd18756827674550e4df34df15d577b15","unique_tag":"pilot-a605ae3-20261005","source_image_index_sha256":"dfef76dca3496fe671b94260998c773fd18756827674550e4df34df15d577b15","amd64_manifest_sha256":"cca8e9a89effc85c6fd7f47968ca0c2bedc4aa7218fd2c923766d554ca9084be","gnu_binary_sha256":"18d1425eb740f65ac2eabe29e40b42f54a859aec8f204d8c6c1f4d3c6be13986"},"auxiliary_images":[{"name":"sift-acceptance-runner","reference":aux,"digest":aux.split("@")[1]}],"resources":{"pod":"sift-trial","resource_quota":"pilot-quota","network_policy":"pilot-deny-all","bundle_config_map":"pilot-bundle"},"private_inputs":[{"secret_name":"trial-credentials","secret_type":"Opaque","keys":["admin","collector","token","registry","public_ca","leaf","key","webhook_token"]}],"bundle":{"root":str(b),"metadata_sha256":sha(b/"bundle-metadata.json"),"render":"render.py","run":"run.py","control":"server-control.py","verify":"verify.py"}}
dpath.write_text(json.dumps(d,separators=(",",":"))+"\n")
PY
fail=0; cases=(); runp(){ local artifact="${3:-$A}"; set +e; PYTHONDONTWRITEBYTECODE=1 "$E" prepare --descriptor "$2" --receipt-dir "$R" --artifact-dir "$artifact" >"$T/$1.out" 2>"$T/$1.err"; x=$?; set -e; printf '%s\n' "$x" >"$T/$1.exit"; cases+=("$1"); echo $x; }
positive_check(){
  local name="$1" x="$2" before=0 after=0 assertion=1
  [ -f "$C" ] && before=$(wc -l <"$C")
  [ "$x" -eq 0 ] || assertion=0
  [ -f "$C" ] && after=$(wc -l <"$C")
  [ "$before" -eq "$after" ] || assertion=0
  [ "$assertion" -eq 1 ] || fail=$((fail+1))
  printf '%s\t%s\t%s\t%s\t%s\n' "$name" 'exit 0' "$assertion" "$before" "$after" >>"$T/assertions.tsv"
}
reject(){
  local calls_before=0 calls_after=0
  [ -f "$C" ] && calls_before=$(wc -l <"$C")
  runp "$1" "$2" >/dev/null
  x=$(<"$T/$1.exit")
  [ -f "$C" ] && calls_after=$(wc -l <"$C")
  local diag=0 assertion=1
  rg -qi "$3" "$T/$1.err" && diag=1 || assertion=0
  [ "$x" -ne 0 ] || assertion=0
  [ "$calls_before" -eq "$calls_after" ] || assertion=0
  [ "$assertion" -eq 1 ] || fail=$((fail+1))
  printf '%s\t%s\t%s\t%s\t%s\n' "$1" "$3" "$diag" "$calls_before" "$calls_after" >>"$T/assertions.tsv"
}
p=$(runp positive "$D"); positive_check positive "$p"
index_digest_artifacts=/private/tmp/aw-sift-pilot-local/qa-approved-index-equality-red-artifacts
mkdir -p "$index_digest_artifacts"; chmod 700 "$index_digest_artifacts"
index_digest_descriptor="$T/image-index-digest-mismatch.json"
jq '.image.digest="sha256:0000000000000000000000000000000000000000000000000000000000000000"' "$D" >"$index_digest_descriptor"; chmod 600 "$index_digest_descriptor"
python3 - "$D" "$index_digest_descriptor" "$index_digest_artifacts" <<'PY'
import json,pathlib,re,shutil,sys
approved_path,alternate_path,artifact_dir=map(pathlib.Path,sys.argv[1:]); approved=json.loads(approved_path.read_text()); alternate=json.loads(alternate_path.read_text())
index='dfef76dca3496fe671b94260998c773fd18756827674550e4df34df15d577b15'
assert approved['image']['source_image_index_sha256']==index and alternate['image']['source_image_index_sha256']==index
assert re.fullmatch(r'sha256:[0-9a-f]{64}',alternate['image']['digest']) and alternate['image']['digest']!='sha256:'+index
changed=[k for k in approved if k!='image' and approved[k]!=alternate[k]]
changed += ['image.'+k for k in approved['image'] if approved['image'][k]!=alternate['image'][k]]
assert changed==['image.digest'],changed
artifact_dir.mkdir(parents=True,exist_ok=True); artifact_dir.chmod(0o700)
for name,path in [('approved-descriptor.json',approved_path),('alternate-digest-descriptor.json',alternate_path)]:
 out=artifact_dir/name; shutil.copyfile(path,out); out.chmod(0o600)
PY
index_digest_calls_before=0; [ -f "$C" ] && index_digest_calls_before=$(wc -l <"$C")
index_digest_run_output=$(runp image_index_digest_mismatch "$index_digest_descriptor")
index_digest_actual_exit=$(<"$T/image_index_digest_mismatch.exit")
index_digest_calls_after=0; [ -f "$C" ] && index_digest_calls_after=$(wc -l <"$C")
index_digest_diag=0; rg -qi 'image|digest' "$T/image_index_digest_mismatch.err" && index_digest_diag=1 || true
cp "$T/positive.exit" "$index_digest_artifacts/approved-positive.exit"; cp "$T/positive.out" "$index_digest_artifacts/approved-positive.stdout"; cp "$T/positive.err" "$index_digest_artifacts/approved-positive.stderr"
cp "$T/image_index_digest_mismatch.exit" "$index_digest_artifacts/alternate-digest.exit"; cp "$T/image_index_digest_mismatch.out" "$index_digest_artifacts/alternate-digest.stdout"; cp "$T/image_index_digest_mismatch.err" "$index_digest_artifacts/alternate-digest.stderr"
[ -f "$C" ] && cp "$C" "$index_digest_artifacts/provider-calls.jsonl" || : >"$index_digest_artifacts/provider-calls.jsonl"
chmod 600 "$index_digest_artifacts"/*
index_digest_case_passed=0
if [ "$index_digest_actual_exit" -ne 0 ] && [ "$index_digest_diag" -eq 1 ] && [ "$index_digest_calls_before" -eq 0 ] && [ "$index_digest_calls_after" -eq 0 ]; then index_digest_case_passed=1; else fail=$((fail+1)); fi
printf 'image_digest_index_equality\timage|digest\t%s\t%s\t%s\n' "$index_digest_case_passed" "$index_digest_calls_before" "$index_digest_calls_after" >>"$T/assertions.tsv"
jq '.run_id="a605ae3-1005" | .resources.pod="sift-pilot-a605ae3-1005"' "$D" >"$T/positive-1005.json"; p=$(runp positive_1005 "$T/positive-1005.json"); positive_check positive_1005 "$p"
jq '. + {private_reference:"/private/sift/secret-map"}' "$D" >"$T/private.json"; reject private "$T/private.json" "private|descriptor keys are not closed"
jq '.bundle.metadata_sha256=("0"*64)' "$D" >"$T/hash.json"; reject metadata_hash "$T/hash.json" metadata
for m in host_network missing_seccomp receiver_privilege helper_privilege missing_resources quota_zero np_egress; do X="$T/$m"; mkdir "$X"; cp -R "$B" "$X/bundle"; sed "s/MUTATION=None/MUTATION='$m'/" "$B/render.py" >"$X/bundle/render.py"; python3 - "$D" "$X/descriptor.json" "$X/bundle" <<'PY'
import hashlib,json,pathlib,sys
d=json.load(open(sys.argv[1]));b=pathlib.Path(sys.argv[3]);s=lambda p:hashlib.sha256(p.read_bytes()).hexdigest();d["bundle"]["root"]=str(b);fs=[{"relative_path":n,"sha256":s(b/n)} for n in ("common.py","render.py","run.py","server-control.py","source.tgz","verify.py")];(b/"bundle-metadata.json").write_text(json.dumps({"schema":"faberline.sift-pilot.bundle-metadata.v1","files":fs},separators=(",",":"))+"\n");d["bundle"]["metadata_sha256"]=s(b/"bundle-metadata.json");pathlib.Path(sys.argv[2]).write_text(json.dumps(d,separators=(",",":"))+"\n")
PY
reject "$m" "$X/descriptor.json" "security|quota|network|resource"; done
make_case(){ local n="$1"; local expected="$2"; shift 2; "$@" >"$T/$n.json"; reject "$n" "$T/$n.json" "$expected" || true; }
make_case nested_unknown 'descriptor|image' jq '.image.unexpected="x"' "$D"
make_case callback_unknown 'bundle mismatch' jq '.bundle.callback="unsupported"' "$D"
make_case duplicate 'duplicate' python3 - "$D" <<'PY'
import pathlib,sys
s=pathlib.Path(sys.argv[1]).read_text(); pathlib.Path(sys.stdout.fileno()).write_text(s) if False else None
print(s.replace('"schema":"faberline.aw.sift-pilot-descriptor.v1"','"schema":"faberline.aw.sift-pilot-descriptor.v1","schema":"duplicate"',1))
PY
make_case nonfinite 'non-finite|invalid' python3 - "$D" <<'PY'
import json,sys
d=json.load(open(sys.argv[1])); d['trial']['cost_cap_usd']=float('nan'); print(json.dumps(d,allow_nan=True))
PY
for n in image_source image_manifest image_binary aux_digest; do jq --arg n "$n" 'if $n=="image_source" then .image.source_image_index_sha256=("0"*64) elif $n=="image_manifest" then .image.amd64_manifest_sha256=("0"*64) elif $n=="image_binary" then .image.gnu_binary_sha256=("0"*64) else .auxiliary_images[0].digest=("sha256:"+ ("0"*64)) end' "$D" >"$T/$n.json"; reject "$n" "$T/$n.json" "image|auxiliary"; done
cp "$D" "$T/descriptor_symlink_target.json"; ln -s "$D" "$T/descriptor_symlink.json"; reject descriptor_symlink "$T/descriptor_symlink.json" "JSON|descriptor|symlink" || true
for n in metadata_symlink callback_symlink; do X="$T/$n"; mkdir "$X"; cp -R "$B" "$X/bundle"; if [ "$n" = metadata_symlink ]; then mv "$X/bundle/bundle-metadata.json" "$X/meta"; ln -s "$X/meta" "$X/bundle/bundle-metadata.json"; else mv "$X/bundle/run.py" "$X/run-real"; ln -s "$X/run-real" "$X/bundle/run.py"; fi; jq --arg root "$X/bundle" '.bundle.root=$root' "$D" >"$X/d.json"; reject "$n" "$X/d.json" "symlink|missing|hash" || true; done
for n in changed_callback missing_callback common_internal_symlink unlisted_render extra_metadata_member; do X="$T/$n"; mkdir "$X"; cp -R "$B" "$X/bundle"; if [ "$n" = changed_callback ]; then printf 'changed\n' >>"$X/bundle/run.py"; elif [ "$n" = missing_callback ]; then rm "$X/bundle/run.py"; elif [ "$n" = common_internal_symlink ]; then cp "$X/bundle/common.py" "$X/bundle/common-copy.py"; rm "$X/bundle/common.py"; ln -s common-copy.py "$X/bundle/common.py"; elif [ "$n" = unlisted_render ]; then cp "$X/bundle/render.py" "$X/bundle/render-active.py"; rm "$X/bundle/render.py"; mv "$X/bundle/render-active.py" "$X/bundle/render.py"; python3 - "$X/bundle/bundle-metadata.json" <<'PY'
import json,sys
p=sys.argv[1]; d=json.load(open(p)); d['files']=[x for x in d['files'] if x['relative_path']!='render.py']; open(p,'w').write(json.dumps(d,separators=(',',':'))+'\n')
PY
else printf 'extra\n' >"$X/bundle/extra.py"; python3 - "$X/bundle/bundle-metadata.json" "$X/bundle/extra.py" <<'PY'
import hashlib,json,sys
p,f=sys.argv[1:]; d=json.load(open(p)); d['files'].append({'relative_path':'extra.py','sha256':hashlib.sha256(open(f,'rb').read()).hexdigest()}); open(p,'w').write(json.dumps(d,separators=(',',':'))+'\n')
PY
fi; python3 - "$D" "$X/d.json" "$X/bundle" <<'PY'
import hashlib,json,pathlib,sys
d=json.load(open(sys.argv[1])); b=pathlib.Path(sys.argv[3]); s=lambda p:hashlib.sha256(p.read_bytes()).hexdigest(); d['bundle']['root']=str(b); d['bundle']['metadata_sha256']=s(b/'bundle-metadata.json'); pathlib.Path(sys.argv[2]).write_text(json.dumps(d,separators=(',',':'))+'\n')
PY
if [ "$n" = common_internal_symlink ]; then reject "$n" "$X/d.json" 'symlink|bundle file'; elif [ "$n" = unlisted_render ]; then reject "$n" "$X/d.json" 'metadata|bundle|render'; elif [ "$n" = extra_metadata_member ]; then reject "$n" "$X/d.json" 'metadata|bundle'; else reject "$n" "$X/d.json" 'hash|missing|metadata|bundle'; fi; done
for phase in run verify cleanup; do set +e; PYTHONDONTWRITEBYTECODE=1 "$E" "$phase" --descriptor "$D" --receipt-dir "$R" --artifact-dir "$A" >"$T/runtime-$phase.out" 2>"$T/runtime-$phase.err"; printf '%s\n' "$?" >"$T/runtime-$phase.exit"; set -e; done
# Add measured file and JSON boundary cases from the frozen local contract.
for n in positive_infinity negative_infinity; do python3 - "$D" "$T/$n.json" "$n" <<'PY'
import pathlib,sys
s=pathlib.Path(sys.argv[1]).read_text(); v='Infinity' if sys.argv[3]=='positive_infinity' else '-Infinity'; old='"cost_cap_usd":10'; assert old in s; pathlib.Path(sys.argv[2]).write_text(s.replace(old,'"cost_cap_usd":'+v,1))
PY
reject "$n" "$T/$n.json" 'non-finite|finite|JSON'; done
for n in absolute_member dotdot_member; do X="$T/$n"; mkdir -p "$X/bundle"; cp -R "$B/." "$X/bundle/"; python3 - "$D" "$X/descriptor.json" "$X/bundle" "$X" "$n" <<'PY'
import hashlib,json,pathlib,sys
d=json.load(open(sys.argv[1])); b=pathlib.Path(sys.argv[3]); outside=pathlib.Path(sys.argv[4]); n=sys.argv[5]; target=outside/'identical-common.py'; target.write_bytes((b/'common.py').read_bytes()); m=json.loads((b/'bundle-metadata.json').read_text())
for e in m['files']:
 if e['relative_path']=='common.py': e['relative_path']=str(target) if n=='absolute_member' else '../identical-common.py'
raw=json.dumps(m,separators=(',',':'))+'\n'; (b/'bundle-metadata.json').write_text(raw); d['bundle']['root']=str(b); d['bundle']['metadata_sha256']=hashlib.sha256(raw.encode()).hexdigest(); pathlib.Path(sys.argv[2]).write_text(json.dumps(d,separators=(',',':'))+'\n')
PY
reject "$n" "$X/descriptor.json" 'bundle|metadata|path|unsafe'; done
X="$T/source_bytes_changed"; mkdir "$X"; cp -R "$B" "$X/bundle"; printf 'tampered synthetic archive\n' >"$X/bundle/source.tgz"; python3 - "$D" "$X/descriptor.json" "$X/bundle" <<'PY'
import json,pathlib,sys
d=json.load(open(sys.argv[1])); d['bundle']['root']=sys.argv[3]; pathlib.Path(sys.argv[2]).write_text(json.dumps(d,separators=(',',':'))+'\n')
PY
reject source_bytes_changed "$X/descriptor.json" 'bundle|hash|source'
mkdir "$T/artifact-real"; chmod 700 "$T/artifact-real"; ln -s "$T/artifact-real" "$T/artifact-leaf-link"; before=0; [ -f "$C" ] && before=$(wc -l <"$C"); runp artifact_leaf_symlink "$D" "$T/artifact-leaf-link" >/dev/null; x=$(<"$T/artifact_leaf_symlink.exit"); after=0; [ -f "$C" ] && after=$(wc -l <"$C"); diag=0; rg -qi 'artifact|directory|symlink' "$T/artifact_leaf_symlink.err" && diag=1 || true; assertion=1; [ "$x" -ne 0 ] && [ "$diag" -eq 1 ] && [ "$before" -eq "$after" ] || assertion=0; [ "$assertion" -eq 1 ] || fail=$((fail+1)); printf 'artifact_leaf_symlink\tartifact|directory|symlink\t%s\t%s\t%s\n' "$assertion" "$before" "$after" >>"$T/assertions.tsv"; cases+=(artifact_leaf_symlink)
mkdir "$T/artifact-mode-755"; chmod 755 "$T/artifact-mode-755"; before=0; [ -f "$C" ] && before=$(wc -l <"$C"); runp artifact_mode_0755 "$D" "$T/artifact-mode-755" >/dev/null; x=$(<"$T/artifact_mode_0755.exit"); after=0; [ -f "$C" ] && after=$(wc -l <"$C"); diag=0; rg -qi 'artifact|directory|0700|mode|unsafe' "$T/artifact_mode_0755.err" && diag=1 || true; assertion=1; [ "$x" -ne 0 ] && [ "$diag" -eq 1 ] && [ "$before" -eq "$after" ] || assertion=0; [ "$assertion" -eq 1 ] || fail=$((fail+1)); printf 'artifact_mode_0755\tartifact|directory|0700|mode|unsafe\t%s\t%s\t%s\n' "$assertion" "$before" "$after" >>"$T/assertions.tsv"; cases+=(artifact_mode_0755)
# Keep one counted failure for each missing runtime fixture.
fail=$((fail+3))
python3 - "$fail" "$T" <<'PY'
import hashlib,json,pathlib,re,sys
t=pathlib.Path(sys.argv[2]); observed={}
for line in (t/"assertions.tsv").read_text().splitlines():
 name,expected,third,before,after=line.split("\t")
 observed[name]={"expected":expected,"third":third,"before":int(before),"after":int(after)}
names={
 "positive":("valid synthetic descriptor and renderer output","exit 0"),
 "positive_1005":("valid synthetic descriptor with a second valid run id","exit 0"),
 "private":("add private_reference at descriptor root","private|descriptor keys are not closed"),
 "metadata_hash":("replace bundle metadata hash with zeroes","metadata"),
 "host_network":("set rendered Pod hostNetwork true","security"),
 "missing_seccomp":("remove Pod RuntimeDefault seccomp profile","security"),
 "receiver_privilege":("enable privilege escalation for receiver","security"),
 "helper_privilege":("enable privilege escalation for control-helper","security"),
 "missing_resources":("remove receiver resource requests and limits","resource"),
 "quota_zero":("set ResourceQuota pods to zero","quota"),
 "np_egress":("add a NetworkPolicy egress rule","network"),
 "nested_unknown":("add unexpected image object field","descriptor|image"),
 "callback_unknown":("add unsupported callback field to closed descriptor bundle object","bundle mismatch"),
 "duplicate":("duplicate descriptor schema JSON key","duplicate"),
 "nonfinite":("set cost_cap_usd to NaN","non-finite|invalid"),
 "image_source":("change source image index digest","image"),
 "image_manifest":("change amd64 manifest digest","image"),
 "image_binary":("change GNU binary digest","image"),
 "aux_digest":("change auxiliary image digest","auxiliary"),
 "descriptor_symlink":("replace descriptor path with symlink","JSON|descriptor|symlink"),
 "metadata_symlink":("replace bundle metadata file with symlink","symlink|missing|hash"),
 "callback_symlink":("replace run callback file with symlink","symlink|missing|hash"),
 "changed_callback":("change bytes of run callback without resealing metadata","hash|missing|metadata|bundle"),
 "missing_callback":("remove run callback","hash|missing|metadata|bundle"),
 "common_internal_symlink":("replace common.py with internal symlink to identical bytes","symlink|bundle file"),
 "unlisted_render":("remove active render.py from closed metadata list","metadata|bundle|render"),
 "extra_metadata_member":("add and declare an extra bundle metadata member","metadata|bundle"),
 "positive_infinity":("replace cost_cap_usd with the JSON token Infinity","non-finite|finite|JSON"),
 "negative_infinity":("replace cost_cap_usd with the JSON token -Infinity","non-finite|finite|JSON"),
 "absolute_member":("replace common.py metadata path with an absolute same-byte regular file and repin metadata","bundle|metadata|path|unsafe"),
 "dotdot_member":("replace common.py metadata path with ../ to a same-byte regular file and repin metadata","bundle|metadata|path|unsafe"),
 "source_bytes_changed":("change source.tgz bytes without changing pinned metadata or declared file hash","bundle|hash|source"),
 "artifact_leaf_symlink":("pass an absolute artifact directory symlink to an owned mode-0700 directory","artifact|directory|symlink"),
 "artifact_mode_0755":("pass an owned regular artifact directory with mode 0755","artifact|directory|0700|mode|unsafe"),
}
results=[]
for name,(mutation,regex) in names.items():
 p=t/(name+".exit")
 if not p.exists(): continue
 exit_code=int(p.read_text()); stderr=(t/(name+".err")).read_text(); positive=name in {"positive","positive_1005"}
 matched=(exit_code==0) if positive else bool(re.search(regex,stderr,re.I)) and exit_code!=0
 evidence=observed[name]; calls_ok=evidence["before"]==evidence["after"]
 asserted=(evidence["third"]=="1") if positive else (evidence["third"]=="1" and exit_code!=0 and calls_ok)
 results.append({"name":name,"mutation":mutation,"expected_exit_condition":"exit 0" if positive else "nonzero exit with matching diagnostic","expected_diagnostic_regex":None if positive else regex,"actual_exit":exit_code,"diagnostic_matched":matched if not positive else None,"case_local_forbidden_command_calls":{"before":evidence["before"],"after":evidence["after"],"asserted":calls_ok},"assertions_passed":asserted})
missing=[]
for phase in ("run","verify","cleanup"):
 n="runtime-"+phase; exit_code=int((t/(n+".exit")).read_text()); stderr=(t/(n+".err")).read_text()
 missing.append({"phase":phase,"actual_exit":exit_code,"observed_diagnostic":stderr,"counted_failure":True,"runtime_qa_implemented":False})
report={"schema":"faberline.aw.sift-pilot.qa-measured-cases-report.v1","safety_command":"PYTHONDONTWRITEBYTECODE=1 bash acceptance/gcp/tests/sift_pilot_safety.sh","command_exit_code":int(sys.argv[1]),"assertion_failures":int(sys.argv[1]),"test_sha256":hashlib.sha256(pathlib.Path("acceptance/gcp/tests/sift_pilot_safety.sh").read_bytes()).hexdigest(),"embedded_template_sha256":"2f3e9fbf13942e92cd34fec7bf4597e03fb5c42459d101b2a54028f343eb2435","actual_cases":results,"missing_phase_fixtures":missing,"failure_list":["missing positive run runtime fixture","missing positive verify runtime fixture","missing positive cleanup runtime fixture"],"scope_questions":[{"name":"intermediate_bundle_symlink","question":"Does non-symlink mean every component of bundle.root, or only each listed bundle file? The frozen contract names non-symlink files and root containment, so this case is not asserted."},{"name":"artifact_intermediate_symlink","question":"Does non-symlink artifact directory prohibit symlinked parent components? The frozen contract names the directory itself, so this case is not asserted."}],"forbidden_command_calls_total":len((t/"calls").read_text().splitlines()) if (t/"calls").exists() else 0,"runtime_qa_implemented":False}
report_path=pathlib.Path("/private/tmp/aw-sift-pilot-local/qa-admission-canonical-path-report.json")
report_path.parent.mkdir(parents=True,exist_ok=True)
report_path.parent.mkdir(parents=True,exist_ok=True)
report_path.write_text(json.dumps(report,sort_keys=True,separators=(",",":"))+"\n")
PY
# Build complete synthetic admission inputs and provider responses before probing the production seam.
python3 - "$T" "$D" "$B" "$E" <<'PY'
import argparse, copy, datetime as dt, hashlib, importlib.util, json, os, pathlib, shutil, stat, subprocess, sys
from decimal import Decimal, ROUND_CEILING
from types import SimpleNamespace

t, source_descriptor, source_bundle, entry = map(pathlib.Path, sys.argv[1:])
contract_path = entry.with_name("sift-pilot-contract.py")
contract_spec = importlib.util.spec_from_file_location("sift_pilot_contract_under_test", contract_path)
contract = importlib.util.module_from_spec(contract_spec)
contract_spec.loader.exec_module(contract)
authority_schema = json.loads(r'''{"$schema":"https://json-schema.org/draft/2020-12/schema","additionalProperties":false,"properties":{"auxiliary_image":{"additionalProperties":false,"properties":{"digest":{"const":"sha256:86442425d7574abb76d00005496e172857dd78b1427f8337be1d15e1ea7f6c74"},"name":{"const":"sift-acceptance-runner"},"reference":{"const":"asia-east1-docker.pkg.dev/axiom-502607/courier/sift-acceptance-runner@sha256:86442425d7574abb76d00005496e172857dd78b1427f8337be1d15e1ea7f6c74"}},"required":["name","reference","digest"],"type":"object"},"descriptor_sha256":{"pattern":"^[0-9a-f]{64}$","type":"string"},"expires_at_utc":{"pattern":"^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$","type":"string"},"image":{"additionalProperties":false,"properties":{"amd64_manifest_sha256":{"const":"cca8e9a89effc85c6fd7f47968ca0c2bedc4aa7218fd2c923766d554ca9084be"},"digest":{"pattern":"^sha256:[0-9a-f]{64}$","type":"string"},"gnu_binary_sha256":{"const":"18d1425eb740f65ac2eabe29e40b42f54a859aec8f204d8c6c1f4d3c6be13986"},"repository":{"const":"asia-east1-docker.pkg.dev/axiom-502607/courier/sift-pilot-a605ae3-20261003"},"source_image_index_sha256":{"const":"dfef76dca3496fe671b94260998c773fd18756827674550e4df34df15d577b15"},"unique_tag":{"pattern":"^[a-z0-9][a-z0-9-]{0,62}$","type":"string"}},"required":["repository","digest","unique_tag","source_image_index_sha256","amd64_manifest_sha256","gnu_binary_sha256"],"type":"object"},"issued_at_utc":{"pattern":"^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$","type":"string"},"limits":{"additionalProperties":false,"properties":{"cost_cap_usd":{"const":10},"max_cloud_seconds":{"const":5400}},"required":["cost_cap_usd","max_cloud_seconds"],"type":"object"},"namespace":{"additionalProperties":false,"properties":{"acquisition_id":{"pattern":"^[0-9a-f]{32}$","type":"string"},"name":{"pattern":"^sift-pilot-[a-z0-9](?:[a-z0-9-]{0,16}[a-z0-9])?$","type":"string"}},"required":["name","acquisition_id"],"type":"object"},"node":{"additionalProperties":false,"properties":{"allocatable":{"additionalProperties":false,"properties":{"cpu_milli":{"minimum":1,"type":"integer"},"ephemeral_storage_bytes":{"minimum":1,"type":"integer"},"memory_bytes":{"minimum":1,"type":"integer"},"pods":{"minimum":1,"type":"integer"}},"required":["cpu_milli","memory_bytes","ephemeral_storage_bytes","pods"],"type":"object"},"name":{"pattern":"^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$","type":"string"},"ready":{"const":true},"uid":{"minLength":1,"type":"string"}},"required":["name","uid","ready","allocatable"],"type":"object"},"permitted_actions":{"items":{"enum":["run","verify","cleanup"]},"maxItems":3,"minItems":1,"type":"array","uniqueItems":true},"render_sha256":{"pattern":"^[0-9a-f]{64}$","type":"string"},"request_sha256":{"const":"ca3dd1eb6804d6bd8981f748c7ff9f67ac6df71ec51dfea382511b5e4f2f351c"},"run_id":{"pattern":"^[a-z0-9](?:[a-z0-9-]{0,16}[a-z0-9])?$","type":"string"},"schema":{"const":"faberline.aw.sift-pilot.controller-runtime-authorization.v1"},"source_commit":{"const":"a605ae3eb16d41c3259ea247fef25788bfba4e3a"},"target":{"additionalProperties":false,"properties":{"cluster":{"const":"axiom-operator-acceptance"},"project_id":{"const":"axiom-502607"},"zone":{"const":"asia-east1-a"}},"required":["project_id","cluster","zone"],"type":"object"},"tls":{"additionalProperties":false,"properties":{"not_after_utc":{"pattern":"^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$","type":"string"}},"required":["not_after_utc"],"type":"object"}},"required":["schema","descriptor_sha256","render_sha256","request_sha256","source_commit","run_id","target","image","auxiliary_image","namespace","permitted_actions","issued_at_utc","expires_at_utc","limits","node","tls"],"title":"faberline.aw.sift-pilot.controller-runtime-authorization.v1","type":"object"}''')

binding = json.loads(r'''{"read_argv_templates":[["kubectl","get","nodes","-o","json"],["kubectl","get","pods","--all-namespaces","-o","json"],["gcloud","container","clusters","describe","axiom-operator-acceptance","--zone=asia-east1-a","--project=axiom-502607","--format=json"],["gcloud","compute","instances","describe","qa-node","--zone=asia-east1-a","--project=axiom-502607","--format=json"],["gcloud","compute","disks","describe","qa-boot","--zone=asia-east1-a","--project=axiom-502607","--format=json"],["gcloud","compute","instance-groups","managed","describe","gke-axiom-operator-ac-acceptance-pool-98749dd9-grp","--zone=asia-east1-a","--project=axiom-502607","--format=json"],["gcloud","artifacts","docker","images","describe","<exact synthetic descriptor repository>:<exact synthetic unique_tag>","--project=axiom-502607","--format=json"],["gcloud","artifacts","docker","tags","list","<exact synthetic descriptor repository>","--project=axiom-502607","--format=json"],["openssl","x509","-enddate","-noout","-in","<synthetic data_dir>/leaf"]]}''')

repo = "asia-east1-docker.pkg.dev/axiom-502607/courier/sift-pilot-a605ae3-20261003"
digest = "sha256:dfef76dca3496fe671b94260998c773fd18756827674550e4df34df15d577b15"
aux = "asia-east1-docker.pkg.dev/axiom-502607/courier/sift-acceptance-runner@sha256:86442425d7574abb76d00005496e172857dd78b1427f8337be1d15e1ea7f6c74"
now = dt.datetime.now(dt.timezone.utc).replace(microsecond=0)
issued = now - dt.timedelta(minutes=1)
expires = now + dt.timedelta(hours=4)
tls_until = now + dt.timedelta(hours=6)
stamp = lambda x: x.strftime("%Y-%m-%dT%H:%M:%SZ")
hexhash = lambda b: hashlib.sha256(b).hexdigest()
cases = [
    ("admission_positive", "valid prepared descriptor, authority, private map, cost input and canned reads", "exit 0"),
    ("admission_missing_authority", "remove only controller-runtime-authorization.json", "authority|authorization"),
    ("admission_expired_authority", "change only expires_at_utc to a past UTC instant and rebind the cost authority SHA", "authority|authorization|expired"),
    ("admission_extra_private_map_key", "add one unknown root key to private-input-map.json", "private|map|closed"),
    ("admission_missing_cost_ceiling", "remove only trace_spans from cost ceiling_evidence", "cost|ceiling|evidence"),
    ("admission_cost_10_01", "set node_hour to 6.3066666666666666; frozen per-term Decimal formula totals 1001 cents", "cost|budget|forecast"),
]
base_descriptor = json.loads(source_descriptor.read_text())
fixture_roots = {}
fixture_meta = {}

def write_json(path, value, mode=0o600):
    raw = json.dumps(value, sort_keys=True, separators=(",", ":"), ensure_ascii=False, allow_nan=False).encode() + b"\n"
    path.write_bytes(raw); os.chmod(path, mode)
    return raw

def cost_total(cost):
    hours = Decimal(5400) / Decimal(3600)
    terms = [
        hours * Decimal(cost["rates_usd"]["node_hour"]),
        hours * Decimal(cost["boot_disk"]["gib"]) * Decimal(cost["rates_usd"]["disk_gib_hour"]),
        hours * Decimal(cost["rates_usd"]["cluster_hour"]),
        Decimal(cost["ceilings"]["log_bytes"]) / Decimal(2**30) * Decimal(cost["rates_usd"]["log_gib"]),
        Decimal(cost["ceilings"]["metric_bytes"]) / Decimal(2**20) * Decimal(cost["rates_usd"]["metric_mib"]),
        Decimal(cost["ceilings"]["prometheus_samples"]) / Decimal(1_000_000) * Decimal(cost["rates_usd"]["prometheus_million_samples"]),
        Decimal(cost["ceilings"]["trace_spans"]) / Decimal(1_000_000) * Decimal(cost["rates_usd"]["trace_million_spans"]),
        Decimal(cost["ceilings"]["internet_bytes"]) / Decimal(2**30) * Decimal(cost["rates_usd"]["internet_gib"]),
    ]
    cents = [int((term * 100).to_integral_value(rounding=ROUND_CEILING)) for term in terms]
    return sum(cents), cents

for name, mutation, expected in cases:
    root = t / "admission" / name
    bundle = root / "bundle"; receipts = root / "receipts"; artifacts = root / "artifacts"; private = root / "private"; data = private / "data"; observations = root / "observations"
    for path in (root, receipts, artifacts, private, data, observations): path.mkdir(parents=True, exist_ok=True); os.chmod(path, 0o700)
    shutil.copytree(source_bundle, bundle); os.chmod(bundle, 0o700)
    descriptor = copy.deepcopy(base_descriptor)
    descriptor["bundle"]["root"] = str(bundle)
    descriptor["image"]["repository"] = repo
    descriptor_path = root / "descriptor.json"; write_json(descriptor_path, descriptor)
    # Local prepare is the source of the descriptor and render hashes used below.
    prep = subprocess.run([str(entry), "prepare", "--descriptor", str(descriptor_path), "--receipt-dir", str(receipts), "--artifact-dir", str(artifacts)], capture_output=True, text=True, env=os.environ.copy())
    prepared = {"exit": prep.returncode, "stdout": prep.stdout, "stderr": prep.stderr}
    descriptor_hash = (receipts / "descriptor.sha256").read_text().strip() if prep.returncode == 0 else ""
    render_hash = (receipts / "render.sha256").read_text().strip() if prep.returncode == 0 else ""
    private_map = {"trial-credentials": {"opaque_ref": "qa-local-slot", "data_dir": str(data)}}
    if name == "admission_extra_private_map_key": private_map["unexpected"] = "SYNTHETIC-UNKNOWN"
    map_path = private / "private-input-map.json"; write_json(map_path, private_map)
    for key in ("admin", "collector", "token", "registry", "public_ca", "leaf", "key", "webhook_token"):
        marker = data / key; marker.write_bytes(("SYNTHETIC-MARKER-" + key + "\n").encode()); os.chmod(marker, 0o600)
    acq = hashlib.sha256(name.encode()).hexdigest()[:32]
    authority = {
        "schema": "faberline.aw.sift-pilot.controller-runtime-authorization.v1",
        "descriptor_sha256": descriptor_hash, "render_sha256": render_hash,
        "request_sha256": descriptor["request_sha256"], "source_commit": descriptor["source_commit"], "run_id": descriptor["run_id"],
        "target": copy.deepcopy(descriptor["target"]),
        "image": {"repository": repo, "digest": digest, "unique_tag": descriptor["image"]["unique_tag"], "source_image_index_sha256": digest.split(":",1)[1], "amd64_manifest_sha256": descriptor["image"]["amd64_manifest_sha256"], "gnu_binary_sha256": descriptor["image"]["gnu_binary_sha256"]},
        "auxiliary_image": {"name": "sift-acceptance-runner", "reference": aux, "digest": aux.split("@",1)[1]},
        "namespace": {"name": "sift-pilot-" + descriptor["run_id"], "acquisition_id": acq}, "permitted_actions": ["run", "verify", "cleanup"],
        "issued_at_utc": stamp(issued), "expires_at_utc": stamp(expires), "limits": {"cost_cap_usd": 10, "max_cloud_seconds": 5400},
        "node": {"name": "qa-node", "uid": "qa-node-uid", "ready": True, "allocatable": {"cpu_milli": 2000, "memory_bytes": 4294967296, "ephemeral_storage_bytes": 21474836480, "pods": 110}},
        "tls": {"not_after_utc": stamp(tls_until)},
    }
    if name == "admission_expired_authority": authority["expires_at_utc"] = stamp(now - dt.timedelta(minutes=1))
    authority_path = receipts / "controller-runtime-authorization.json"
    authority_bytes = write_json(authority_path, authority)
    rates = {"node_hour": "0.07759188", "disk_gib_hour": "0.000054795", "cluster_hour": "0.10", "log_gib": "0.50", "metric_mib": "0.2580", "prometheus_million_samples": "0.060", "trace_million_spans": "0.20", "internet_gib": "0.23"}
    if name == "admission_cost_10_01": rates["node_hour"] = "6.3066666666666666"
    ceilings = {"internet_bytes": 536870912, "log_bytes": 0, "metric_bytes": 1048576, "prometheus_samples": 10000, "trace_spans": 0}
    evidence = {key: {"basis": "verified_frozen_output_bound", "sha256": hexhash(("synthetic-evidence:" + key).encode())} for key in ("log_bytes", "metric_bytes", "prometheus_samples", "trace_spans")}
    if name == "admission_missing_cost_ceiling": evidence.pop("trace_spans")
    cost = {"schema": "faberline.aw.sift-pilot.cost-inputs.v1", "authorization_sha256": hexhash(authority_bytes), "descriptor_sha256": descriptor_hash,
        "observed_at": stamp(now), "region": "asia-east1", "destination": "internet", "machine_type": "e2-standard-2", "boot_disk": {"type": "pd-standard", "gib": 100},
        "ceilings": ceilings, "ceiling_evidence": evidence, "rates_usd": rates,
        "price_sources": ["https://cloud.google.com/kubernetes-engine/pricing", "https://cloud.google.com/compute/all-pricing", "https://cloud.google.com/products/observability/pricing", "https://cloud.google.com/artifact-registry/pricing", "https://cloud.google.com/vpc/network-pricing"]}
    if name == "admission_expired_authority":
        cost["authorization_sha256"] = hexhash(authority_bytes)
    cost_path = receipts / "controller-cost-inputs.json"; cost_bytes = write_json(cost_path, cost)
    if name == "admission_missing_authority": authority_path.unlink()
    private_path = map_path
    node = {"apiVersion":"v1","kind":"NodeList","items":[{"metadata":{"name":"qa-node","uid":"qa-node-uid","labels":{"kubernetes.io/arch":"amd64","node.kubernetes.io/instance-type":"e2-standard-2","cloud.google.com/gke-nodepool":"acceptance-pool"}},"spec":{"providerID":"gce://axiom-502607/asia-east1-a/qa-node"},"status":{"allocatable":{"cpu":"2","memory":"4Gi","ephemeral-storage":"20Gi","pods":"110"},"conditions":[{"type":"Ready","status":"True"},{"type":"MemoryPressure","status":"False"},{"type":"DiskPressure","status":"False"},{"type":"PIDPressure","status":"False"}]}}]}
    pods = {"apiVersion":"v1","kind":"PodList","items":[]}
    cluster = {"name":"axiom-operator-acceptance","location":"asia-east1-a","project":"axiom-502607","autopilot":{"enabled":False},"releaseChannel":{"channel":"REGULAR"},"nodePools":[{"name":"data-plane-pool","config":{"machineType":"e2-standard-2"},"autoscaling":{"enabled":True,"minNodeCount":0,"maxNodeCount":3},"instanceGroupUrls":["https://www.googleapis.com/compute/v1/projects/axiom-502607/zones/asia-east1-a/instanceGroupManagers/gke-axiom-operator-ac-data-plane-pool-b6747d4e-grp"]}, {"name":"acceptance-pool","config":{"machineType":"e2-standard-2"},"autoscaling":{"enabled":True,"minNodeCount":1,"maxNodeCount":3},"instanceGroupUrls":["https://www.googleapis.com/compute/v1/projects/axiom-502607/zones/asia-east1-a/instanceGroupManagers/gke-axiom-operator-ac-acceptance-pool-98749dd9-grp"]}],"loggingConfig":{"componentConfig":{"enableComponents":["SYSTEM_COMPONENTS","WORKLOADS"]}},"monitoringConfig":{"managedPrometheusConfig":{"enabled":True}}}
    instance = {"name":"qa-node","zone":"https://www.googleapis.com/compute/v1/projects/axiom-502607/zones/asia-east1-a","machineType":"https://www.googleapis.com/compute/v1/projects/axiom-502607/zones/asia-east1-a/machineTypes/e2-standard-2","disks":[{"boot":True,"source":"https://www.googleapis.com/compute/v1/projects/axiom-502607/zones/asia-east1-a/disks/qa-boot","type":"PERSISTENT"}],"guestAccelerators":[],"disksLocalSsds":0}
    disk = {"name":"qa-boot","zone":"https://www.googleapis.com/compute/v1/projects/axiom-502607/zones/asia-east1-a","type":"https://www.googleapis.com/compute/v1/projects/axiom-502607/zones/asia-east1-a/diskTypes/pd-standard","sizeGb":"100"}
    group = {"name":"gke-axiom-operator-ac-acceptance-pool-98749dd9-grp","targetSize":1,"status":{"isStable":True},"currentActions":{"none":1,"creating":0,"creatingWithoutRetries":0,"recreating":0,"deleting":0,"abandoning":0,"restarting":0,"refreshing":0,"starting":0}}
    image = {"image_summary":{"digest":digest,"fully_qualified_digest":repo+"@"+digest}}
    registry_root = "projects/axiom-502607/locations/asia-east1/repositories/courier/packages/sift-pilot-a605ae3-20261003"
    tags = [{"tag":registry_root + "/tags/" + descriptor["image"]["unique_tag"],"image":repo,"version":registry_root + "/versions/" + digest.replace(":", "%3A")}]
    tls_text = "notAfter=" + tls_until.strftime("%b") + " " + str(tls_until.day) + tls_until.strftime(" %H:%M:%S %Y GMT") + "\n"
    responses = {}
    def add(argv, value, raw=None):
        argv = tuple(argv); body = raw if raw is not None else json.dumps(value,sort_keys=True,separators=(",",":" )).encode() + b"\n"
        file = observations / ("response-" + str(len(responses)).zfill(2) + (".txt" if raw is not None else ".json")); file.write_bytes(body); os.chmod(file,0o600)
        responses[argv] = body
    argv_templates = binding["read_argv_templates"]
    replacements = {"<approved node name>":"qa-node","<single boot disk name from exact approved instance>":"qa-boot","<exact synthetic descriptor repository>:<exact synthetic unique_tag>":repo+":"+descriptor["image"]["unique_tag"],"<exact synthetic descriptor repository>":repo,"<synthetic data_dir>/leaf":str(data/"leaf")}
    values = [node,pods,cluster,instance,disk,group,image,tags]
    for template,value in zip(argv_templates[:8],values): add([replacements.get(x,x) for x in template],value)
    add([replacements.get(x,x) for x in argv_templates[8]],None,tls_text.encode())
    observation_argvs = [
        ("gcloud","logging","sinks","list","--project=axiom-502607","--format=json"),
        ("gcloud","logging","metrics","list","--project=axiom-502607","--format=json"),
        ("gcloud","logging","buckets","list","--location=global","--project=axiom-502607","--format=json"),
        ("kubectl","get","operatorconfig","-n","gmp-public","config","-o","json"),
        ("kubectl","get","podmonitorings.monitoring.googleapis.com","--all-namespaces","-o","json"),
        ("kubectl","get","clusterpodmonitorings.monitoring.googleapis.com","-o","json"),
        ("kubectl","get","clusternodemonitorings.monitoring.googleapis.com","-o","json"),
        ("kubectl","get","opentelemetrycollectors.opentelemetry.io","--all-namespaces","-o","json"),
        ("kubectl","get","instrumentation.opentelemetry.io","--all-namespaces","-o","json"),
        ("kubectl","get","mutatingwebhookconfigurations","-o","json"),
    ]
    project_bucket = "logging.googleapis.com/projects/axiom-502607/locations/global/buckets/"
    bucket_root = "projects/axiom-502607/locations/global/buckets/"
    observation_values = [
        [{"name":"projects/axiom-502607/sinks/_Required","destination":project_bucket+"_Required","disabled":False},{"name":"projects/axiom-502607/sinks/_Default","destination":project_bucket+"_Default","disabled":False}],
        [],
        [{"name":bucket_root+"_Required","retentionDays":400},{"name":bucket_root+"_Default","retentionDays":30}],
        {"apiVersion":"monitoring.googleapis.com/v1","kind":"OperatorConfig","metadata":{"name":"config","namespace":"gmp-public"},"spec":{"collection":{"filter":{"matchOneOf":[]}}}},
        {"apiVersion":"monitoring.googleapis.com/v1","kind":"PodMonitoringList","items":[]},
        {"apiVersion":"monitoring.googleapis.com/v1","kind":"ClusterPodMonitoringList","items":[]},
        {"apiVersion":"monitoring.googleapis.com/v1","kind":"ClusterNodeMonitoringList","items":[]},
        {"apiVersion":"opentelemetry.io/v1alpha1","kind":"OpenTelemetryCollectorList","items":[]},
        {"apiVersion":"opentelemetry.io/v1alpha1","kind":"InstrumentationList","items":[]},
        {"apiVersion":"admissionregistration.k8s.io/v1","kind":"MutatingWebhookConfigurationList","items":[]},
    ]
    for argv,value in zip(observation_argvs,observation_values): add(argv,value)
    fixture_roots[name] = {"root":str(root),"descriptor":str(descriptor_path),"receipt_dir":str(receipts),"artifact_dir":str(artifacts),"private_root":str(private),"authority":str(authority_path),"cost":str(cost_path),"private_map":str(private_map),"observations":str(observations)}
    mutation_verified = (not authority_path.exists()) if name=="admission_missing_authority" else (authority["expires_at_utc"]==stamp(now-dt.timedelta(minutes=1))) if name=="admission_expired_authority" else ("unexpected" in private_map) if name=="admission_extra_private_map_key" else ("trace_spans" not in evidence) if name=="admission_missing_cost_ceiling" else (rates["node_hour"]=="6.3066666666666666") if name=="admission_cost_10_01" else True
    fixture_meta[name] = {"mutation_verified":mutation_verified,"fixture_paths":{"root":str(root),"descriptor":str(descriptor_path),"receipt_dir":str(receipts),"artifact_dir":str(artifacts),"private_root":str(private),"private_map":str(map_path),"cost_input":str(cost_path)},"prepare":prepared,"descriptor_sha256":descriptor_hash,"render_sha256":render_hash,"authority_sha256":hexhash(authority_bytes),"cost_sha256":hexhash(cost_bytes),"private_marker_count":len(list(data.iterdir())),"authority_mode":oct(stat.S_IMODE(authority_path.stat().st_mode)) if authority_path.exists() else "absent","cost_mode":oct(stat.S_IMODE(cost_path.stat().st_mode)),"private_map_mode":oct(stat.S_IMODE(private_path.stat().st_mode)),"private_root_mode":oct(stat.S_IMODE(private.stat().st_mode)),"data_dir_mode":oct(stat.S_IMODE(data.stat().st_mode)),"provider_response_hashes":{p.name:hexhash(p.read_bytes()) for p in sorted(observations.iterdir())}}
    # Validate closed authority schema and fixture permissions before API discovery.
    import jsonschema
    jsonschema.validate(authority, authority_schema)
    assert len(list(data.iterdir())) == 8 and all(stat.S_IMODE(p.stat().st_mode)==0o600 and p.is_file() and not p.is_symlink() for p in data.iterdir())
    assert stat.S_IMODE(private.stat().st_mode)==0o700 and stat.S_IMODE(data.stat().st_mode)==0o700
    assert (not authority_path.exists()) if name=="admission_missing_authority" else stat.S_IMODE(authority_path.stat().st_mode)==0o600
    assert all(stat.S_IMODE(pathlib.Path(p).stat().st_mode)==0o600 for p in (cost_path,map_path))
    assert cost["schema"] == "faberline.aw.sift-pilot.cost-inputs.v1" and len(cost["ceiling_evidence"]) == (3 if name=="admission_missing_cost_ceiling" else 4)

def compute(case_name):
    f=fixture_roots[case_name]; c=json.loads(pathlib.Path(f["cost"]).read_text()); return cost_total(c)
base_total, base_terms = compute("admission_positive")
over_total, over_terms = compute("admission_cost_10_01")
assert over_total == 1001, (over_total,over_terms)

class FakeProvider:
    def __init__(self, files):
        self.responses={}
        self.calls=[]; self.deadlines=[]; self.write_attempts=0; self.fixture_error=None
    def bind(self, items): self.responses=items
    def call(self, argv, *, deadline_monotonic_ns):
        argv=tuple(argv); self.calls.append(argv); self.deadlines.append(deadline_monotonic_ns)
        if any(x in argv for x in ("create","delete","apply","restart","scale","run","supervisor")): self.write_attempts+=1
        if argv not in self.responses:
            self.fixture_error="unexpected provider argv: "+repr(argv)
            raise AssertionError(self.fixture_error)
        raw=self.responses[argv]
        return SimpleNamespace(returncode=0,stdout=raw,stderr=b"")

class FakeClock:
    def __init__(self): self.calls=0; self.value=1_000_000_000
    def __call__(self): self.calls+=1; return self.value

def build_response_map(case_name):
    f=fixture_roots[case_name]; directory=pathlib.Path(f["observations"]); m={}
    # Exact argv are taken from the frozen templates and the paths in this case.
    descriptor=json.loads(pathlib.Path(f["descriptor"]).read_text()); data=pathlib.Path(f["private_root"])/"data"
    replace={"<approved node name>":"qa-node","<single boot disk name from exact approved instance>":"qa-boot","<exact synthetic descriptor repository>:<exact synthetic unique_tag>":repo+":"+descriptor["image"]["unique_tag"],"<exact synthetic descriptor repository>":repo,"<synthetic data_dir>/leaf":str(data/"leaf")}
    for template in binding["read_argv_templates"]:
        argv=tuple(replace.get(x,x) for x in template)
        expected_suffix=".txt" if argv[0]=="openssl" else ".json"
        candidates=sorted(p for p in directory.iterdir() if p.suffix==expected_suffix and p not in [q for q in []])
        # Each fixture binds one response per exact argv in frozen template order.
        index=binding["read_argv_templates"].index(template)
        candidate=directory/("response-"+str(index).zfill(2)+expected_suffix)
        if candidate.exists(): m[argv]=candidate.read_bytes()
    observation_argvs = [
        ("gcloud","logging","sinks","list","--project=axiom-502607","--format=json"),
        ("gcloud","logging","metrics","list","--project=axiom-502607","--format=json"),
        ("gcloud","logging","buckets","list","--location=global","--project=axiom-502607","--format=json"),
        ("kubectl","get","operatorconfig","-n","gmp-public","config","-o","json"),
        ("kubectl","get","podmonitorings.monitoring.googleapis.com","--all-namespaces","-o","json"),
        ("kubectl","get","clusterpodmonitorings.monitoring.googleapis.com","-o","json"),
        ("kubectl","get","clusternodemonitorings.monitoring.googleapis.com","-o","json"),
        ("kubectl","get","opentelemetrycollectors.opentelemetry.io","--all-namespaces","-o","json"),
        ("kubectl","get","instrumentation.opentelemetry.io","--all-namespaces","-o","json"),
        ("kubectl","get","mutatingwebhookconfigurations","-o","json"),
    ]
    for offset,argv in enumerate(observation_argvs,9):
        candidate=directory/("response-"+str(offset).zfill(2)+".json")
        if candidate.exists(): m[argv]=candidate.read_bytes()
    return m

# All case files, hashes, modes and positive prepare results now exist before method discovery.
for name,_,_ in cases:
    assert fixture_meta[name]["prepare"]["exit"] == 0, fixture_meta[name]["prepare"]
spec=importlib.util.spec_from_file_location("sift_pilot_contract_admission",contract_path)
module=importlib.util.module_from_spec(spec); spec.loader.exec_module(module)
admit=getattr(module,"admit_run",None); context_type=getattr(module,"AdmissionContext",None)
results=[]; expected_regex={name:expect for name,_,expect in cases}
for name,mutation,expected in cases:
    f=fixture_roots[name]; provider=FakeProvider(f["observations"]); provider.bind(build_response_map(name)); clock=FakeClock()
    args=argparse.Namespace(phase="run",descriptor=f["descriptor"],receipt_dir=f["receipt_dir"],artifact_dir=f["artifact_dir"],private_root=f["private_root"])
    actual_exit=3; stdout=""; stderr="unimplemented production seam: admit_run(args, *, provider, clock_ns) is absent"; result_status="blocked_missing_production_seam"; context_fields=None
    case_pass=False; admission_checks={}
    if callable(admit):
        try:
            if name=="admission_positive":
                try:
                    admit(args,provider=provider,clock_ns=clock)
                    raise AssertionError("first observation unexpectedly returned without controller binding")
                except Exception as first_exc:
                    if type(first_exc).__name__!="ContractError" or str(first_exc)!="cost observation ready for controller review": raise
                    observation_receipt=pathlib.Path(f["receipt_dir"])/"cost-observation.json"
                    receipt_value=json.loads(observation_receipt.read_text())
                    cost_file=pathlib.Path(f["cost"]); cost_value=json.loads(cost_file.read_text())
                    cost_value["observation_binding"]=receipt_value["controller_binding"]
                    write_json(cost_file,cost_value)
                value=admit(args,provider=provider,clock_ns=clock)
            else:
                value=admit(args,provider=provider,clock_ns=clock)
            actual_exit=0; stdout=""; stderr=""; result_status="returned"
            context_fields={key:getattr(value,key,None) for key in ("descriptor_sha256","render_sha256","authorization_sha256","namespace_name","acquisition_id","node_name","node_uid","main_image_digest","outer_deadline_monotonic_ns","cost_cents","deadline_path")}
            expected_fields={"descriptor_sha256":fixture_meta[name]["descriptor_sha256"],"render_sha256":fixture_meta[name]["render_sha256"],"authorization_sha256":fixture_meta[name]["authority_sha256"],"namespace_name":"sift-pilot-qapositive01","acquisition_id":hashlib.sha256(name.encode()).hexdigest()[:32],"node_name":"qa-node","node_uid":"qa-node-uid","main_image_digest":digest,"cost_cents":695}
            if name=="admission_positive":
                deadline_path=pathlib.Path(context_fields["deadline_path"])
                deadline_state=json.loads(deadline_path.read_text())
                expected_argv=list(provider.responses)
                deadline_ok=(context_fields["outer_deadline_monotonic_ns"]==5_401_000_000_000 and deadline_state["started_monotonic_ns"]==1_000_000_000 and deadline_state["deadline_monotonic_ns"]==context_fields["outer_deadline_monotonic_ns"] and all(x==context_fields["outer_deadline_monotonic_ns"] for x in provider.deadlines))
                fields_ok=all(context_fields.get(k)==v for k,v in expected_fields.items()) and context_fields["outer_deadline_monotonic_ns"]==deadline_state["deadline_monotonic_ns"] and deadline_path==pathlib.Path(f["receipt_dir"])/"pilot-deadline.json"
                calls_ok=provider.calls==expected_argv*2 and provider.write_attempts==0 and len(provider.calls)==38
                admission_checks={"context_fields_match":fields_ok,"deadline_state":deadline_state,"outer_deadline_is_5400_seconds":deadline_ok,"two_exact_nineteen_read_observation_passes":calls_ok,"provider_writes_zero":provider.write_attempts==0,"clock_calls":clock.calls,"expected_clock_calls":4,"first_observation_review_then_bound_retry":True,"receipt_mode":oct(stat.S_IMODE(observation_receipt.stat().st_mode)),"observation_controller_binding":receipt_value["controller_binding"]}
                case_pass=fields_ok and deadline_ok and calls_ok and clock.calls>=2
                if not case_pass:
                    actual_exit=1; result_status="admission_context_or_read_sequence_mismatch"; stderr="AdmissionContext deadline, fields, or exact read sequence mismatch"
        except Exception as exc:
            actual_exit=1; result_status="raised"; stderr=type(exc).__name__+": "+str(exc)
    diag=bool(__import__("re").search(expected,stderr,__import__("re").I)) if name!="admission_positive" else case_pass
    expected_prefix=list(provider.calls) if name=="admission_positive" else (list(provider.responses) if name=="admission_cost_10_01" else [])
    if name!="admission_positive": case_pass=actual_exit!=0 and diag and provider.calls==expected_prefix and provider.write_attempts==0
    if name!="admission_positive" and actual_exit==0: result_status="unexpected_acceptance"; case_pass=False
    result={"name":name,"mutation":mutation,"actual_exit":actual_exit,"stdout":stdout,"stderr":stderr,"expected_diagnostic":expected,"diagnostic_match":diag,"case_passed":case_pass,"status":result_status,"fixture_constructed":True,"fixture_self_check":fixture_meta[name],"provider_argv":provider.calls,"provider_deadlines":provider.deadlines,"exact_safe_argv_prefix":provider.calls,"safe_read_count":len(provider.calls),"provider_writes":provider.write_attempts,"provider_fixture_error":provider.fixture_error,"clock_calls":clock.calls,"admission_checks":admission_checks}
    if context_fields is not None: result["context_fields"]=context_fields
    if name=="admission_positive": result["positive_cost_cents_independent"]=base_total
    results.append(result)

# Exercise the production admission composition seam with a real forward clock
# first, then change only the injected clock progression.
clock_seam_result={"positive":{},"backward":{}}
if callable(admit):
    f=fixture_roots["admission_positive"]
    seam_args=argparse.Namespace(phase="run",descriptor=f["descriptor"],receipt_dir=f["receipt_dir"],artifact_dir=f["artifact_dir"],private_root=f["private_root"])
    forward_provider=FakeProvider(f["observations"]); forward_provider.bind(build_response_map("admission_positive")); forward_clock=FakeClock()
    try:
        forward_context=admit(seam_args,provider=forward_provider,clock_ns=forward_clock)
        clock_seam_result["positive"]={"actual_exit":0,"cost_cents":getattr(forward_context,"cost_cents",None),"safe_reads":len(forward_provider.calls),"provider_writes":forward_provider.write_attempts,"argv_prefix":forward_provider.calls,"context_type":type(forward_context).__name__}
        assert clock_seam_result["positive"]["cost_cents"]==695 and len(forward_provider.calls)==19 and forward_provider.write_attempts==0
    except Exception as exc:
        clock_seam_result["positive"]={"actual_exit":1,"error":type(exc).__name__+": "+str(exc),"safe_reads":len(forward_provider.calls),"provider_writes":forward_provider.write_attempts,"argv_prefix":forward_provider.calls}
    backward_provider=FakeProvider(f["observations"]); backward_provider.bind(build_response_map("admission_positive"))
    clock_values=iter([999_999_999])
    try:
        admit(seam_args,provider=backward_provider,clock_ns=lambda: next(clock_values))
        clock_seam_result["backward"]={"actual_exit":0,"error":None,"safe_reads":len(backward_provider.calls),"provider_writes":backward_provider.write_attempts,"argv_prefix":backward_provider.calls}
    except Exception as exc:
        clock_seam_result["backward"]={"actual_exit":1,"error":type(exc).__name__+": "+str(exc),"safe_reads":len(backward_provider.calls),"provider_writes":backward_provider.write_attempts,"argv_prefix":backward_provider.calls}
    clock_seam_result["backward"]["case_passed"]=clock_seam_result["positive"].get("actual_exit")==0 and clock_seam_result["backward"].get("error")=="ContractError: monotonic clock moved backward" and clock_seam_result["backward"].get("safe_reads")==0 and clock_seam_result["backward"].get("provider_writes")==0
pathlib.Path("/private/tmp/aw-sift-pilot-local/runtime-clock-seam.json").write_text(json.dumps(clock_seam_result,sort_keys=True,separators=(",",":"))+"\n")

report_path=pathlib.Path("/private/tmp/aw-sift-pilot-local/qa-admission-canonical-path-report.json")
report=json.loads(report_path.read_text()); report["admission_cases"]=results
report["admission_fixture_self_check"]={"case_directories_constructed":len(fixture_roots),"all_prepare_exit_zero":all(x["prepare"]["exit"]==0 for x in fixture_meta.values()),"authority_json_schema_valid":True,"all_required_modes_valid":True,"private_marker_files_per_case":8,"provider_response_files_per_case":9,"positive_formula_cents":base_total,"positive_formula_term_cents":base_terms,"binding_positive_oracle_cents":67,"positive_oracle_match":base_total==67,"over_limit_formula_cents":over_total,"binding_over_limit_oracle_cents":1001,"over_limit_oracle_match":over_total==1001,"formula":"Decimal full 5400-second duration; round every term upward to cents, then sum"}
report["admission_stage"]={"production_api_present":callable(admit),"production_api":"admit_run(args, *, provider, clock_ns) -> AdmissionContext","production_api_lookup_attempted":True,"production_api_attempted":True,"production_api_call_attempted":callable(admit),"blocker":None if callable(admit) else "sift-pilot-contract.py has no admit_run or AdmissionContext","complete_fixtures_built_before_api_discovery":True,"fixture_binding_sha256":"b16b78e75c5552e05b1e61837079df29baf8ab76a88826a9ff3775b0771219c9","pinned_helper_sha256":"a14994e3587af1e1d22f7b1bc45ec2eca63d4bfe1be4f00f315ea0aa9a3eae5f"}
failures=sum(1 for x in results if not x["case_passed"])
if base_total!=67: failures+=1
report["admission_stage_failures"]=failures
report["command_exit_code"]=int(report.get("command_exit_code",0))+failures
report["assertion_failures"]=int(report.get("assertion_failures",0))+failures
if base_total!=67: report.setdefault("failure_list",[]).append("positive fixture formula does not equal the 67-cent oracle")
if not callable(admit): report.setdefault("failure_list",[]).extend("admission case blocked: "+x["name"]+"; missing admit_run" for x in results)
report.setdefault("failure_list",[]).extend("admission case failed: "+x["name"]+"; "+x["stderr"] for x in results if not x["case_passed"])
report["self_contained_runtime_dependencies"]={"controller_files_read_at_test_runtime":[],"template_embedded":True,"authority_schema_embedded":True,"argv_binding_embedded":True,"report_output_path":"/private/tmp/aw-sift-pilot-local/qa-admission-canonical-path-report.json"}
report_path.write_text(json.dumps(report,sort_keys=True,separators=(",",":"))+"\n")
print("admission fixtures built:",len(fixture_roots),"positive formula cents:",base_total,"over-limit cents:",over_total,"production API present:",callable(admit))
PY
# Self-contained synthetic stdio-v2 rendered structure and prepare mutations.
export SIFT_V2_RENDER_B64='eyJkZXNjcmlwdG9yX3NoYTI1NiI6IjhkZDIzOGU4ZmNhYTVjMjg3NTcyMWM2MzcyNmRjNDQyYzE3Zjk4YzU4YzMyMjE4OWYwMmY3NDA1MGU0OGVjZGUiLCJwaGFzZSI6InJlbmRlciIsInJlc291cmNlcyI6W3siYXBpVmVyc2lvbiI6InYxIiwia2luZCI6IlBvZCIsIm1ldGFkYXRhIjp7Im5hbWUiOiJzaWZ0LXRyaWFsIn0sInNwZWMiOnsiYWN0aXZlRGVhZGxpbmVTZWNvbmRzIjo1NDAwLCJhdXRvbW91bnRTZXJ2aWNlQWNjb3VudFRva2VuIjpmYWxzZSwiY29udGFpbmVycyI6W3siYXJncyI6WyJzZXJ2ZSIsIi0taG9zdCIsIjAuMC4wLjAiLCItLXBvcnQiLCI3MzgwIiwiLS1ncnBjLXBvcnQiLCI0MzE3IiwiLS1kYXRhLWRpciIsIi92YXIvbGliL3NpZnQiLCItLWxvZy1sZXZlbCIsIm9mZiJdLCJjb21tYW5kIjpbIi9sYXVuY2hlci9zdGRpby1udWxsIiwiL3Vzci9sb2NhbC9iaW4vc2lmdCJdLCJlbnYiOlt7Im5hbWUiOiJTSUZUX0FVVEgiLCJ2YWx1ZSI6InJlcXVpcmVkIn0seyJuYW1lIjoiU0lGVF9UT0tFTl9SRUdJU1RSWV9GSUxFIiwidmFsdWUiOiIvY3JlZGVudGlhbHMvcmVnaXN0cnkifSx7Im5hbWUiOiJTSUZUX0NPTlRST0xfUFJPSkVDVFMiLCJ2YWx1ZSI6InNpZnQtcGlsb3QtOGRkMjM4ZThmY2FhNWMyOCJ9LHsibmFtZSI6IlNJRlRfV0VCSE9PS19TRUNSRVRfRElSRUNUT1JZIiwidmFsdWUiOiIvY3JlZGVudGlhbHMifSx7Im5hbWUiOiJTSUZUX1dFQkhPT0tfQUxMT1dFRF9IT1NUUyIsInZhbHVlIjoibG9jYWxob3N0In0seyJuYW1lIjoiU1NMX0NFUlRfRklMRSIsInZhbHVlIjoiL2NyZWRlbnRpYWxzL3B1YmxpY19jYSJ9LHsibmFtZSI6IlNJRlRfVE9LRU4iLCJ2YWx1ZUZyb20iOnsic2VjcmV0S2V5UmVmIjp7ImtleSI6InRva2VuIiwibmFtZSI6InRyaWFsLWNyZWRlbnRpYWxzIn19fV0sImltYWdlIjoiYXNpYS1lYXN0MS1kb2NrZXIucGtnLmRldi9heGlvbS01MDI2MDcvY291cmllci9zaWZ0LXBpbG90LWE2MDVhZTMtMjAyNjEwMDNAc2hhMjU2OmRmZWY3NmRjYTM0OTZmZTY3MWI5NDI2MDk5OGM3NzNmZDE4NzU2ODI3Njc0NTUwZTRkZjM0ZGYxNWQ1NzdiMTUiLCJpbWFnZVB1bGxQb2xpY3kiOiJJZk5vdFByZXNlbnQiLCJuYW1lIjoic2VydmVyIiwicmVhZGluZXNzUHJvYmUiOnsiaHR0cEdldCI6eyJwYXRoIjoiL3JlYWR5eiIsInBvcnQiOjczODB9LCJwZXJpb2RTZWNvbmRzIjoyLCJ0aW1lb3V0U2Vjb25kcyI6MX0sInJlc291cmNlcyI6eyJsaW1pdHMiOnsiY3B1IjoiMTAwMG0iLCJlcGhlbWVyYWwtc3RvcmFnZSI6IjJHaSIsIm1lbW9yeSI6IjJHaSJ9LCJyZXF1ZXN0cyI6eyJjcHUiOiIyNTBtIiwiZXBoZW1lcmFsLXN0b3JhZ2UiOiI1MTJNaSIsIm1lbW9yeSI6IjUxMk1pIn19LCJzZWN1cml0eUNvbnRleHQiOnsiYWxsb3dQcml2aWxlZ2VFc2NhbGF0aW9uIjpmYWxzZSwiY2FwYWJpbGl0aWVzIjp7ImRyb3AiOlsiQUxMIl19LCJyZWFkT25seVJvb3RGaWxlc3lzdGVtIjp0cnVlLCJydW5Bc0dyb3VwIjo2NTUzMiwicnVuQXNOb25Sb290Ijp0cnVlLCJydW5Bc1VzZXIiOjY1NTMyfSwidm9sdW1lTW91bnRzIjpbeyJtb3VudFBhdGgiOiIvdmFyL2xpYi9zaWZ0IiwibmFtZSI6ImRhdGEiLCJyZWFkT25seSI6ZmFsc2V9LHsibW91bnRQYXRoIjoiL2NyZWRlbnRpYWxzIiwibmFtZSI6ImNyZWRlbnRpYWxzIiwicmVhZE9ubHkiOnRydWV9LHsibW91bnRQYXRoIjoiL3RtcCIsIm5hbWUiOiJ0bXAiLCJyZWFkT25seSI6ZmFsc2V9LHsibW91bnRQYXRoIjoiL2xhdW5jaGVyIiwibmFtZSI6ImxhdW5jaGVyIiwicmVhZE9ubHkiOnRydWV9XX0seyJjb21tYW5kIjpbIi9sYXVuY2hlci9zdGRpby1udWxsIiwicHl0aG9uMyIsIi11IiwiLWMiLCJpbXBvcnQganNvbixzaHV0aWwsc3lzLHRpbWVcbmZyb20gcGF0aGxpYiBpbXBvcnQgUGF0aFxuc3lzLnBhdGguaW5zZXJ0KDAsJy9vcHQvc2lmdC1waWxvdCcpXG5mcm9tIGNvbW1vbiBpbXBvcnQgc291cmNlX3NjcmlwdHNcbnN5cy5wYXRoLmluc2VydCgwLHN0cihzb3VyY2Vfc2NyaXB0cygnL3JlY2VpdmVyL3NvdXJjZScpKSlcbnNodXRpbC5jb3B5ZmlsZSgnL2NyZWRlbnRpYWxzL2tleScsJy9yZWNlaXZlci9rZXkucGVtJylcbnNodXRpbC5jb3B5ZmlsZSgnL2NyZWRlbnRpYWxzL2xlYWYnLCcvcmVjZWl2ZXIvc2VydmVyLnBlbScpXG5QYXRoKCcvcmVjZWl2ZXIvdG9rZW4nKS53cml0ZV90ZXh0KGpzb24ubG9hZHMoUGF0aCgnL2NyZWRlbnRpYWxzL3BpbG90Lmpzb24nKS5yZWFkX3RleHQoKSlbJ2JlYXJlcl90b2tlbiddKVxuZnJvbSBwaWxvdF9yZWNlaXZlciBpbXBvcnQgc2VydmVyXG5zZXJ2ZXIoJy9yZWNlaXZlcicsNDQzLGhvc3Q9JzEyNy4wLjAuMScpLnNlcnZlX2ZvcmV2ZXIoKVxuIl0sImVudiI6W3sibmFtZSI6IlBZVEhPTkRPTlRXUklURUJZVEVDT0RFIiwidmFsdWUiOiIxIn1dLCJpbWFnZSI6ImFzaWEtZWFzdDEtZG9ja2VyLnBrZy5kZXYvYXhpb20tNTAyNjA3L2NvdXJpZXIvc2lmdC1hY2NlcHRhbmNlLXJ1bm5lckBzaGEyNTY6ODY0NDI0MjVkNzU3NGFiYjc2ZDAwMDA1NDk2ZTE3Mjg1N2RkNzhiMTQyN2Y4MzM3YmUxZDE1ZTFlYTdmNmM3NCIsImltYWdlUHVsbFBvbGljeSI6IklmTm90UHJlc2VudCIsIm5hbWUiOiJyZWNlaXZlciIsInJlc291cmNlcyI6eyJsaW1pdHMiOnsiY3B1IjoiMTAwbSIsImVwaGVtZXJhbC1zdG9yYWdlIjoiMzJNaSIsIm1lbW9yeSI6IjEyOE1pIn0sInJlcXVlc3RzIjp7ImNwdSI6IjI1bSIsImVwaGVtZXJhbC1zdG9yYWdlIjoiMTZNaSIsIm1lbW9yeSI6IjY0TWkifX0sInNlY3VyaXR5Q29udGV4dCI6eyJhbGxvd1ByaXZpbGVnZUVzY2FsYXRpb24iOmZhbHNlLCJjYXBhYmlsaXRpZXMiOnsiZHJvcCI6WyJBTEwiXX0sInJlYWRPbmx5Um9vdEZpbGVzeXN0ZW0iOnRydWUsInJ1bkFzR3JvdXAiOjY1NTMyLCJydW5Bc05vblJvb3QiOnRydWUsInJ1bkFzVXNlciI6NjU1MzJ9LCJzdGFydHVwUHJvYmUiOnsiZXhlYyI6eyJjb21tYW5kIjpbInB5dGhvbjMiLCItYyIsImltcG9ydCBodHRwLmNsaWVudCxzc2w7Yz1odHRwLmNsaWVudC5IVFRQU0Nvbm5lY3Rpb24oJ2xvY2FsaG9zdCcsNDQzLHRpbWVvdXQ9MSxjb250ZXh0PXNzbC5jcmVhdGVfZGVmYXVsdF9jb250ZXh0KGNhZmlsZT0nL2NyZWRlbnRpYWxzL3B1YmxpY19jYScpKTtjLnJlcXVlc3QoJ0dFVCcsJy9yZWFkeXonKTtyPWMuZ2V0cmVzcG9uc2UoKTthc3NlcnQgci5zdGF0dXM9PTIwMCJdfSwiZmFpbHVyZVRocmVzaG9sZCI6NDUsInBlcmlvZFNlY29uZHMiOjJ9LCJ2b2x1bWVNb3VudHMiOlt7Im1vdW50UGF0aCI6Ii9yZWNlaXZlciIsIm5hbWUiOiJyZWNlaXZlciIsInJlYWRPbmx5IjpmYWxzZX0seyJtb3VudFBhdGgiOiIvb3B0L3NpZnQtcGlsb3QiLCJuYW1lIjoiYnVuZGxlIiwicmVhZE9ubHkiOnRydWV9LHsibW91bnRQYXRoIjoiL2NyZWRlbnRpYWxzIiwibmFtZSI6ImNyZWRlbnRpYWxzIiwicmVhZE9ubHkiOnRydWV9LHsibW91bnRQYXRoIjoiL2xhdW5jaGVyIiwibmFtZSI6ImxhdW5jaGVyIiwicmVhZE9ubHkiOnRydWV9XX0seyJjb21tYW5kIjpbIi9sYXVuY2hlci9zdGRpby1udWxsIiwicHl0aG9uMyIsIi11IiwiLWMiLCJpbXBvcnQgdGltZTtmcm9tIHBhdGhsaWIgaW1wb3J0IFBhdGg7UGF0aCgnL3dvcmsvY29udHJvbCcpLm1rZGlyKG1vZGU9MG83MDAsZXhpc3Rfb2s9VHJ1ZSk7dGltZS5zbGVlcCg1NDAwKSJdLCJlbnYiOlt7Im5hbWUiOiJQWVRIT05ET05UV1JJVEVCWVRFQ09ERSIsInZhbHVlIjoiMSJ9LHsibmFtZSI6IlRSSUFMX1BST0pFQ1QiLCJ2YWx1ZSI6InNpZnQtcGlsb3QtOGRkMjM4ZThmY2FhNWMyOCJ9LHsibmFtZSI6IlBPRF9VSUQiLCJ2YWx1ZUZyb20iOnsiZmllbGRSZWYiOnsiZmllbGRQYXRoIjoibWV0YWRhdGEudWlkIn19fSx7Im5hbWUiOiJQT0RfTkFNRVNQQUNFIiwidmFsdWVGcm9tIjp7ImZpZWxkUmVmIjp7ImZpZWxkUGF0aCI6Im1ldGFkYXRhLm5hbWVzcGFjZSJ9fX0seyJuYW1lIjoiTk9ERV9OQU1FIiwidmFsdWVGcm9tIjp7ImZpZWxkUmVmIjp7ImZpZWxkUGF0aCI6InNwZWMubm9kZU5hbWUifX19XSwiaW1hZ2UiOiJhc2lhLWVhc3QxLWRvY2tlci5wa2cuZGV2L2F4aW9tLTUwMjYwNy9jb3VyaWVyL3NpZnQtYWNjZXB0YW5jZS1ydW5uZXJAc2hhMjU2Ojg2NDQyNDI1ZDc1NzRhYmI3NmQwMDAwNTQ5NmUxNzI4NTdkZDc4YjE0MjdmODMzN2JlMWQxNWUxZWE3ZjZjNzQiLCJpbWFnZVB1bGxQb2xpY3kiOiJJZk5vdFByZXNlbnQiLCJuYW1lIjoiY29udHJvbC1oZWxwZXIiLCJyZXNvdXJjZXMiOnsibGltaXRzIjp7ImNwdSI6IjMwMG0iLCJlcGhlbWVyYWwtc3RvcmFnZSI6IjFHaSIsIm1lbW9yeSI6IjUxMk1pIn0sInJlcXVlc3RzIjp7ImNwdSI6IjEwMG0iLCJlcGhlbWVyYWwtc3RvcmFnZSI6IjI1Nk1pIiwibWVtb3J5IjoiMjU2TWkifX0sInNlY3VyaXR5Q29udGV4dCI6eyJhbGxvd1ByaXZpbGVnZUVzY2FsYXRpb24iOmZhbHNlLCJjYXBhYmlsaXRpZXMiOnsiZHJvcCI6WyJBTEwiXX0sInJlYWRPbmx5Um9vdEZpbGVzeXN0ZW0iOnRydWUsInJ1bkFzR3JvdXAiOjY1NTMyLCJydW5Bc05vblJvb3QiOnRydWUsInJ1bkFzVXNlciI6NjU1MzJ9LCJ2b2x1bWVNb3VudHMiOlt7Im1vdW50UGF0aCI6Ii93b3JrIiwibmFtZSI6IndvcmsiLCJyZWFkT25seSI6ZmFsc2V9LHsibW91bnRQYXRoIjoiL3JlY2VpdmVyIiwibmFtZSI6InJlY2VpdmVyIiwicmVhZE9ubHkiOmZhbHNlfSx7Im1vdW50UGF0aCI6Ii9vcHQvc2lmdC1waWxvdCIsIm5hbWUiOiJidW5kbGUiLCJyZWFkT25seSI6dHJ1ZX0seyJtb3VudFBhdGgiOiIvY3JlZGVudGlhbHMiLCJuYW1lIjoiY3JlZGVudGlhbHMiLCJyZWFkT25seSI6dHJ1ZX0seyJtb3VudFBhdGgiOiIvdG1wIiwibmFtZSI6InRtcCIsInJlYWRPbmx5IjpmYWxzZX0seyJtb3VudFBhdGgiOiIvbGF1bmNoZXIiLCJuYW1lIjoibGF1bmNoZXIiLCJyZWFkT25seSI6dHJ1ZX1dfV0sImluaXRDb250YWluZXJzIjpbeyJjb21tYW5kIjpbIi9iaW4vc2giLCItYyIsImV4ZWMgcHl0aG9uMyAtYyBcIiQxXCIgPi9kZXYvbnVsbCAyPiYxIiwiLS0iLCJpbXBvcnQgc3lzO3N5cy5kb250X3dyaXRlX2J5dGVjb2RlPVRydWU7c3lzLnBhdGguaW5zZXJ0KDAsJy9vcHQvc2lmdC1waWxvdCcpO2Zyb20gcmVuZGVyIGltcG9ydCBMQVVOQ0hFUl9JTlNUQUxMO2V4ZWMoTEFVTkNIRVJfSU5TVEFMTCkiXSwiaW1hZ2UiOiJhc2lhLWVhc3QxLWRvY2tlci5wa2cuZGV2L2F4aW9tLTUwMjYwNy9jb3VyaWVyL3NpZnQtYWNjZXB0YW5jZS1ydW5uZXJAc2hhMjU2Ojg2NDQyNDI1ZDc1NzRhYmI3NmQwMDAwNTQ5NmUxNzI4NTdkZDc4YjE0MjdmODMzN2JlMWQxNWUxZWE3ZjZjNzQiLCJpbWFnZVB1bGxQb2xpY3kiOiJJZk5vdFByZXNlbnQiLCJuYW1lIjoiaW5zdGFsbC1zdGRpbyIsInJlc291cmNlcyI6eyJsaW1pdHMiOnsiY3B1IjoiMTAwbSIsImVwaGVtZXJhbC1zdG9yYWdlIjoiMTZNaSIsIm1lbW9yeSI6IjEyOE1pIn0sInJlcXVlc3RzIjp7ImNwdSI6IjI1bSIsImVwaGVtZXJhbC1zdG9yYWdlIjoiOE1pIiwibWVtb3J5IjoiNjRNaSJ9fSwic2VjdXJpdHlDb250ZXh0Ijp7ImFsbG93UHJpdmlsZWdlRXNjYWxhdGlvbiI6ZmFsc2UsImNhcGFiaWxpdGllcyI6eyJkcm9wIjpbIkFMTCJdfSwicmVhZE9ubHlSb290RmlsZXN5c3RlbSI6dHJ1ZSwicnVuQXNHcm91cCI6NjU1MzIsInJ1bkFzTm9uUm9vdCI6dHJ1ZSwicnVuQXNVc2VyIjo2NTUzMn0sInZvbHVtZU1vdW50cyI6W3sibW91bnRQYXRoIjoiL2xhdW5jaGVyIiwibmFtZSI6ImxhdW5jaGVyIiwicmVhZE9ubHkiOmZhbHNlfSx7Im1vdW50UGF0aCI6Ii9vcHQvc2lmdC1waWxvdCIsIm5hbWUiOiJidW5kbGUiLCJyZWFkT25seSI6dHJ1ZX1dfV0sInJlc3RhcnRQb2xpY3kiOiJBbHdheXMiLCJzZWN1cml0eUNvbnRleHQiOnsiZnNHcm91cCI6NjU1MzIsInJ1bkFzR3JvdXAiOjY1NTMyLCJydW5Bc1VzZXIiOjY1NTMyLCJzZWNjb21wUHJvZmlsZSI6eyJ0eXBlIjoiUnVudGltZURlZmF1bHQifSwic3lzY3RscyI6W3sibmFtZSI6Im5ldC5pcHY0LmlwX3VucHJpdmlsZWdlZF9wb3J0X3N0YXJ0IiwidmFsdWUiOiIwIn1dfSwic2hhcmVQcm9jZXNzTmFtZXNwYWNlIjp0cnVlLCJ0ZXJtaW5hdGlvbkdyYWNlUGVyaW9kU2Vjb25kcyI6MjUsInZvbHVtZXMiOlt7ImVtcHR5RGlyIjp7InNpemVMaW1pdCI6IjE2TWkifSwibmFtZSI6ImxhdW5jaGVyIn0seyJlbXB0eURpciI6eyJzaXplTGltaXQiOiIxR2kifSwibmFtZSI6IndvcmsifSx7ImVtcHR5RGlyIjp7InNpemVMaW1pdCI6IjJHaSJ9LCJuYW1lIjoiZGF0YSJ9LHsiZW1wdHlEaXIiOnsic2l6ZUxpbWl0IjoiMTZNaSJ9LCJuYW1lIjoicmVjZWl2ZXIifSx7ImVtcHR5RGlyIjp7Im1lZGl1bSI6Ik1lbW9yeSIsInNpemVMaW1pdCI6IjE2TWkifSwibmFtZSI6InRtcCJ9LHsiY29uZmlnTWFwIjp7ImRlZmF1bHRNb2RlIjoyOTIsIm5hbWUiOiJwaWxvdC1idW5kbGUifSwibmFtZSI6ImJ1bmRsZSJ9LHsibmFtZSI6ImNyZWRlbnRpYWxzIiwic2VjcmV0Ijp7ImRlZmF1bHRNb2RlIjoyODgsIml0ZW1zIjpbeyJrZXkiOiJhZG1pbiIsInBhdGgiOiJhZG1pbiJ9LHsia2V5IjoiY29sbGVjdG9yIiwicGF0aCI6ImNvbGxlY3RvciJ9LHsia2V5IjoidG9rZW4iLCJwYXRoIjoidG9rZW4ifSx7ImtleSI6InJlZ2lzdHJ5IiwicGF0aCI6InJlZ2lzdHJ5In0seyJrZXkiOiJwdWJsaWNfY2EiLCJwYXRoIjoicHVibGljX2NhIn0seyJrZXkiOiJsZWFmIiwicGF0aCI6ImxlYWYifSx7ImtleSI6ImtleSIsInBhdGgiOiJrZXkifSx7ImtleSI6IndlYmhvb2tfdG9rZW4iLCJwYXRoIjoicGlsb3QuanNvbiJ9XSwic2VjcmV0TmFtZSI6InRyaWFsLWNyZWRlbnRpYWxzIn19XX19LHsiYXBpVmVyc2lvbiI6InYxIiwia2luZCI6IlJlc291cmNlUXVvdGEiLCJtZXRhZGF0YSI6eyJuYW1lIjoicGlsb3QtcXVvdGEifSwic3BlYyI6eyJoYXJkIjp7ImxpbWl0cy5jcHUiOiIxNTAwbSIsImxpbWl0cy5lcGhlbWVyYWwtc3RvcmFnZSI6IjRHaSIsImxpbWl0cy5tZW1vcnkiOiIzR2kiLCJwb2RzIjoiMSIsInJlcXVlc3RzLmNwdSI6IjUwMG0iLCJyZXF1ZXN0cy5lcGhlbWVyYWwtc3RvcmFnZSI6IjFHaSIsInJlcXVlc3RzLm1lbW9yeSI6IjFHaSJ9fX0seyJhcGlWZXJzaW9uIjoibmV0d29ya2luZy5rOHMuaW8vdjEiLCJraW5kIjoiTmV0d29ya1BvbGljeSIsIm1ldGFkYXRhIjp7Im5hbWUiOiJwaWxvdC1kZW55LWFsbCJ9LCJzcGVjIjp7ImVncmVzcyI6W10sImluZ3Jlc3MiOltdLCJwb2RTZWxlY3RvciI6e30sInBvbGljeVR5cGVzIjpbIkluZ3Jlc3MiLCJFZ3Jlc3MiXX19XSwicmVzdGFydF90YXJnZXQiOnsiYWNrX3BhdGgiOiIvd29yay9jb250cm9sL2Fjay5qc29uIiwiaGVscGVyX2NvbnRhaW5lciI6ImNvbnRyb2wtaGVscGVyIiwiaGVscGVyX3BhdGgiOiIvb3B0L3NpZnQtcGlsb3Qvc2VydmVyLWNvbnRyb2wucHkiLCJoZWxwZXJfc2hhMjU2IjoiNDg1NmQzM2ViOGFmOGQxOGNlZjgzMGExZDVmNTMyNTg1MmIyMGQxZGZlZDE2Y2I2OThiZDBkNWEzNTIzMjNiNiIsInBvZCI6InNpZnQtdHJpYWwiLCJyZXF1ZXN0X3BhdGgiOiIvd29yay9jb250cm9sL3JlcXVlc3QuanNvbiIsInNlcnZlcl9jb250YWluZXIiOiJzZXJ2ZXIifSwicnVubmVyX3RhcmdldCI6eyJjb250YWluZXIiOiJjb250cm9sLWhlbHBlciIsInBvZCI6InNpZnQtdHJpYWwifSwic2NoZW1hIjoiZmFiZXJsaW5lLmF3LnNpZnQtcGlsb3QucmVuZGVyLW91dHB1dC52MSJ9Cg=='
python3 - "$T" "$D" "$B" "$E" <<'PYV2'
import base64,hashlib,json,os,pathlib,re,shutil,subprocess,sys
root,srcdesc,srcbundle,entry=map(pathlib.Path,sys.argv[1:])
base=json.loads(base64.b64decode(os.environ['SIFT_V2_RENDER_B64']))
aux='asia-east1-docker.pkg.dev/axiom-502607/courier/sift-acceptance-runner@sha256:86442425d7574abb76d00005496e172857dd78b1427f8337be1d15e1ea7f6c74'
install=['/bin/sh','-c','exec python3 -c "$1" >/dev/null 2>&1','--',"import sys;sys.dont_write_bytecode=True;sys.path.insert(0,'/opt/sift-pilot');from render import LAUNCHER_INSTALL;exec(LAUNCHER_INSTALL)"]
rndr=r'''#!/usr/bin/env python3
import argparse,base64,json,os
p=argparse.ArgumentParser();p.add_argument('--input');p.add_argument('--output');a=p.parse_args();i=json.load(open(a.input));o=json.loads(base64.b64decode("EMBED"));o['descriptor_sha256']=i['descriptor_sha256'];r=i['resources'];o['resources'][0]['metadata']['name']=r['pod'];o['resources'][1]['metadata']['name']=r['resource_quota'];o['resources'][2]['metadata']['name']=r['network_policy'];s=o['resources'][0]['spec'];s['containers'][0]['image']=i['main_image'];[c.update(image=i['auxiliary_image']) for c in s['containers'][1:]];z=s['initContainers'][0];z['image']=i['auxiliary_image']
for v in s['volumes']:
 if v.get('name')=='bundle':v['configMap']['name']=r['bundle_config_map']
m=os.environ.get('SIFT_V2_MUTATION','')
if m=='image':z['image']='synthetic.invalid/wrong@sha256:'+'0'*64
elif m=='env':z['env']=[{'name':'SYNTHETIC_SECRET','valueFrom':{'secretKeyRef':{'name':'synthetic-marker','key':'marker'}}}]
elif m=='security':z['securityContext']['allowPrivilegeEscalation']=True
elif m=='command':z['command'][-1]='synthetic installer command mutation'
elif m=='mount':
 for c in s['containers']:
  for x in c['volumeMounts']:
   if x.get('mountPath')=='/launcher':x['readOnly']=False
elif m=='volume':
 for x in s['volumes']:
  if x.get('name')=='launcher':x['emptyDir'].pop('sizeLimit',None)
json.dump(o,open(a.output,'w'),separators=(',',':'))
'''
# Embed exact public render in the generated synthetic renderer.
rndr=rndr.replace('EMBED',os.environ['SIFT_V2_RENDER_B64'])
checks={};results=[]
for name,mutation in [('positive',None),('init_image','image'),('init_secret_env','env'),('init_security','security'),('init_install_command','command'),('writable_stdio_mount','mount'),('unbounded_launcher_volume','volume')]:
 case=root/('stdio-v2-'+name);bundle=case/'bundle';rec=case/'receipts';art=case/'artifacts'
 if case.exists():shutil.rmtree(case)
 case.mkdir(mode=0o700);shutil.copytree(srcbundle,bundle);os.chmod(bundle,0o700);rec.mkdir(mode=0o700);art.mkdir(mode=0o700)
 (bundle/'render.py').write_text(rndr);os.chmod(bundle/'render.py',0o600)
 sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest();names=('common.py','render.py','run.py','server-control.py','source.tgz','verify.py')
 meta={'schema':'faberline.sift-pilot.bundle-metadata.v1','files':[{'relative_path':n,'sha256':sha(bundle/n)} for n in names]};raw=json.dumps(meta,sort_keys=True,separators=(',',':')).encode()+b'\n';(bundle/'bundle-metadata.json').write_bytes(raw);os.chmod(bundle/'bundle-metadata.json',0o600)
 d=json.loads(srcdesc.read_text());d['bundle']['root']=str(bundle);d['bundle']['metadata_sha256']=hashlib.sha256(raw).hexdigest();dp=case/'descriptor.json';dp.write_text(json.dumps(d,separators=(',',':'))+'\n');os.chmod(dp,0o600)
 cmd=[str(entry),'prepare','--descriptor',str(dp),'--receipt-dir',str(rec),'--artifact-dir',str(art)];env=os.environ.copy();env.pop('SIFT_V2_MUTATION',None);positive=subprocess.run(cmd,capture_output=True,text=True,env=env)
 if mutation:
  env['SIFT_V2_MUTATION']=mutation;actual=subprocess.run(cmd,capture_output=True,text=True,env=env);regex={'image':'init|image|render','env':'init|secret|env|render','security':'init|security|render','command':'init|command|render','mount':'mount|launcher|stdio|render','volume':'volume|launcher|size|render'}[mutation];diag=actual.returncode!=0 and bool(re.search(regex,actual.stderr,re.I));baseok=positive.returncode==0;passed=baseok and diag
  results.append({'name':name,'mutation':mutation,'actual_exit':actual.returncode,'stdout':actual.stdout,'stderr':actual.stderr,'base_positive_exit':positive.returncode,'negative_base_valid':baseok,'expected_diagnostic_regex':regex,'diagnostic_match':diag,'case_passed':passed,'forbidden_call_count':len(pathlib.Path(os.environ['SIFT_PILOT_FORBIDDEN_CALLS']).read_text().splitlines()) if pathlib.Path(os.environ['SIFT_PILOT_FORBIDDEN_CALLS']).exists() else 0})
 else:
  rendered=json.loads((rec/'render-output.json').read_text()) if (rec/'render-output.json').exists() else None
  if rendered:
   pod=rendered['resources'][0];sp=pod['spec'];ic=sp['initContainers'];checks={'one_fixed_init':len(ic)==1 and ic[0].get('name')=='install-stdio','fixed_aux_image':ic[0].get('image')==aux,'no_init_env':not ic[0].get('env'),'exact_install_command':ic[0].get('command')==install,'exact_init_security':ic[0].get('securityContext')=={'allowPrivilegeEscalation':False,'capabilities':{'drop':['ALL']},'readOnlyRootFilesystem':True,'runAsGroup':65532,'runAsNonRoot':True,'runAsUser':65532},'one_16Mi_launcher':sum(v.get('name')=='launcher' and v.get('emptyDir',{}).get('sizeLimit')=='16Mi' for v in sp['volumes'])==1,'regular_stdio_mounts_readonly':all(m.get('readOnly') is True for c in sp['containers'] for m in c['volumeMounts'] if m.get('mountPath')=='/launcher'),'no_service_token':sp.get('automountServiceAccountToken') is False,'deadline_5400':sp.get('activeDeadlineSeconds')==5400,'namespace_constraints_preserved':[x.get('kind') for x in rendered['resources']]==['Pod','ResourceQuota','NetworkPolicy']}
  else:checks={'render_output_created':False}
  results.append({'name':name,'actual_exit':positive.returncode,'stdout':positive.stdout,'stderr':positive.stderr,'self_check':checks,'case_passed':positive.returncode==0 and all(checks.values()),'forbidden_call_count':len(pathlib.Path(os.environ['SIFT_PILOT_FORBIDDEN_CALLS']).read_text().splitlines()) if pathlib.Path(os.environ['SIFT_PILOT_FORBIDDEN_CALLS']).exists() else 0})
prior=json.loads(pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-admission-canonical-path-report.json').read_text())
v2_failures=[x['name'] for x in results if not x['case_passed']]
total_failures=list(prior.get('failure_list',[]))+['stdio-v2 mutation accepted: '+n for n in v2_failures]
report={'schema':'faberline.aw.sift-pilot.qa-stdio-v2-render-report.v1','assignment_sha256':'f017cdf9f566e9d87632f35b2fe1ee281b24983207ca31517440d73d7fc2449c','safety_command':'PYTHONDONTWRITEBYTECODE=1 bash acceptance/gcp/tests/sift_pilot_safety.sh','actual_command_exit_code':int(prior.get('command_exit_code',0))+len(v2_failures),'preserved_prepare_cases':34,'preserved_admission_cases':len(prior.get('admission_cases',[])),'preserved_missing_phase_gaps':[x['phase'] for x in prior.get('missing_phase_fixtures',[])],'actual_cases':results,'failure_list':total_failures,'stdio_v2_mutation_failures':v2_failures,'forbidden_command_calls_total':len(pathlib.Path(os.environ['SIFT_PILOT_FORBIDDEN_CALLS']).read_text().splitlines()) if pathlib.Path(os.environ['SIFT_PILOT_FORBIDDEN_CALLS']).exists() else 0,'candidate_accepted':False,'runtime_self_contained':True,'embedded_render_sha256':'6b20b5e8c3a394716245110c422888c56d04315c66a15a6a17c27363ccbc997f','helper_sha256':'a14994e3587af1e1d22f7b1bc45ec2eca63d4bfe1be4f00f315ea0aa9a3eae5f'}
pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-stdio-v2-render-report.json').write_text(json.dumps(report,sort_keys=True,separators=(',',':'))+'\n')
print('stdio-v2 cases:',len(results),'failures:',len(report['failure_list']),'positive exit:',results[0]['actual_exit'])
PYV2
# Exercise the real run entry with exact-argv synthetic provider executables.
python3 - "$T" "$E" <<'PYRUN'
import argparse,hashlib,importlib.util,json,os,pathlib,shutil,stat,subprocess,sys,time
from types import SimpleNamespace
T,entry=map(pathlib.Path,sys.argv[1:]); entry_path=entry; root=T/'admission'/'admission_positive'; rec=root/'receipts'; art=root/'artifacts'; desc=root/'descriptor.json'; private=root/'private'; obs=root/'observations'; d=json.loads(desc.read_text()); image=d['image']; repo=image['repository']; tag=image['unique_tag']; data=private/'data'
contract_spec=importlib.util.spec_from_file_location('sift_pilot_contract_run_fixture',entry_path.with_name('sift-pilot-contract.py'));contract=importlib.util.module_from_spec(contract_spec);contract_spec.loader.exec_module(contract);admit=contract.admit_run
allowed=[
 (['kubectl','get','nodes','-o','json'],'response-00.json'),
 (['kubectl','get','pods','--all-namespaces','-o','json'],'response-01.json'),
 (['gcloud','container','clusters','describe','axiom-operator-acceptance','--zone=asia-east1-a','--project=axiom-502607','--format=json'],'response-02.json'),
 (['gcloud','compute','instances','describe','qa-node','--zone=asia-east1-a','--project=axiom-502607','--format=json'],'response-03.json'),
 (['gcloud','compute','disks','describe','qa-boot','--zone=asia-east1-a','--project=axiom-502607','--format=json'],'response-04.json'),
 (['gcloud','compute','instance-groups','managed','describe','gke-axiom-operator-ac-acceptance-pool-98749dd9-grp','--zone=asia-east1-a','--project=axiom-502607','--format=json'],'response-05.json'),
 (['gcloud','artifacts','docker','images','describe',repo+':'+tag,'--project=axiom-502607','--format=json'],'response-06.json'),
 (['gcloud','artifacts','docker','tags','list',repo,'--project=axiom-502607','--format=json'],'response-07.json'),
 (['openssl','x509','-enddate','-noout','-in',str(data/'leaf')],'response-08.txt'),
 (['gcloud','logging','sinks','list','--project=axiom-502607','--format=json'],'response-09.json'),
 (['gcloud','logging','metrics','list','--project=axiom-502607','--format=json'],'response-10.json'),
 (['gcloud','logging','buckets','list','--location=global','--project=axiom-502607','--format=json'],'response-11.json'),
 (['kubectl','get','operatorconfig','-n','gmp-public','config','-o','json'],'response-12.json'),
 (['kubectl','get','podmonitorings.monitoring.googleapis.com','--all-namespaces','-o','json'],'response-13.json'),
 (['kubectl','get','clusterpodmonitorings.monitoring.googleapis.com','-o','json'],'response-14.json'),
 (['kubectl','get','clusternodemonitorings.monitoring.googleapis.com','-o','json'],'response-15.json'),
 (['kubectl','get','opentelemetrycollectors.opentelemetry.io','--all-namespaces','-o','json'],'response-16.json'),
 (['kubectl','get','instrumentation.opentelemetry.io','--all-namespaces','-o','json'],'response-17.json'),
 (['kubectl','get','mutatingwebhookconfigurations','-o','json'],'response-18.json')]
runroot=T/'run-restart-probe'; binpath=runroot/'bin'; binpath.mkdir(parents=True,exist_ok=True); log=runroot/'calls.jsonl'; config=runroot/'allowed.json'; state=runroot/'provider-state'; state.mkdir(mode=0o700,exist_ok=True); (state/'files').mkdir(mode=0o700,exist_ok=True)
rows=[{'argv':a,'response':str(obs/f)} for a,f in allowed]
config.write_text(json.dumps(rows,separators=(',',':'))); tool=r'''#!/usr/bin/env python3
import hashlib,json,os,pathlib,subprocess,sys,time
name=pathlib.Path(sys.argv[0]).name; argv=[name,*sys.argv[1:]]; base=pathlib.Path(os.environ['RUN_FAKE_STATE']); files=base/'files'; log=pathlib.Path(os.environ['RUN_FAKE_LOG']); allowed=json.loads(pathlib.Path(os.environ['RUN_FAKE_ALLOWED']).read_text()); match=next((x for x in allowed if x['argv']==argv),None); mutation=os.environ.get('RUN_FAKE_MUTATION',''); failures=json.loads(os.environ.get('RUN_FAKE_FAILURES_JSON','{}'))
def record(code,out=b'',err=b'',payload=b''):
 if mutation=='changed_deadline' and not (base/'deadline-mutated').exists():
  deadline_path=pathlib.Path(os.environ['RUN_FAKE_RECEIPT'])/'pilot-deadline.json'
  if deadline_path.is_file():
   deadline_data=json.loads(deadline_path.read_text());deadline_data['deadline_monotonic_ns']+=1;deadline_path.write_text(json.dumps(deadline_data,sort_keys=True,separators=(',',':'))+'\n');deadline_path.chmod(0o600);(base/'deadline-mutated').write_text('1')
 row={'argv':argv,'matched':bool(match) if match else name=='kubectl','returncode':code,'stdout_sha256':hashlib.sha256(out).hexdigest(),'stderr':err.decode('utf-8','replace'),'input_sha256':hashlib.sha256(payload).hexdigest() if payload else None,'monotonic_ns':time.monotonic_ns(),'python_executable':sys.executable,'python_version':list(sys.version_info[:3])}
 if os.environ.get('RUN_FAKE_TRACE_RUNTIME_FACTS')=='1':
  receipt=pathlib.Path(os.environ['RUN_FAKE_RECEIPT']); dp=receipt/'pilot-deadline.json'; fp=receipt/'runtime-facts.json'; cp=receipt/'controller-cost-inputs.json'
  row['runtime_facts_trace']={'deadline_present':dp.is_file(),'deadline':json.loads(dp.read_text()) if dp.is_file() else None,'facts_present':fp.is_file(),'cost_present':cp.is_file()}
 with log.open('a') as f:f.write(json.dumps(row,separators=(',',':'))+'\n')
 if out:sys.stdout.buffer.write(out)
 if err:sys.stderr.buffer.write(err)
 raise SystemExit(code)
def emit(value):return (json.dumps(value,sort_keys=True,separators=(',',':'))+'\n').encode()
def read(path):return (files/pathlib.Path(path).name).read_bytes()
def write(path,data):
 if path=='/work/control/request.json' and (base/'source-current.json').is_file():
  incoming=json.loads(data); source_req=json.loads((base/'source-current.json').read_text())
  with (base/'host-request-overwrites.jsonl').open('a') as f:f.write(json.dumps({'source_request_id':source_req['request_id'],'host_request_id':incoming.get('request_id'),'source_action':source_req['action'],'host_action':incoming.get('action'),'same_id':source_req['request_id']==incoming.get('request_id')},sort_keys=True,separators=(',',':'))+'\n')
 if path=='/work/control/ack.json' and (base/'source-current.json').is_file():
  ack=json.loads(data); source_req=json.loads((base/'source-current.json').read_text())
  with (base/'ack-observations.jsonl').open('a') as f:f.write(json.dumps({'source_request_id':source_req['request_id'],'ack_request_id':ack.get('request_id'),'same_id':source_req['request_id']==ack.get('request_id'),'monotonic_ns':time.monotonic_ns()},sort_keys=True,separators=(',',':'))+'\n')
 (files/pathlib.Path(path).name).write_bytes(data)
if match:
 failure=failures.get(json.dumps(argv,separators=(',',':')))
 if failure: record(int(failure.get('returncode',1)),b'',str(failure.get('stderr','synthetic provider read failure')).encode())
 record(0,pathlib.Path(match['response']).read_bytes())
if name=='openssl' and argv[1:3]==['dgst','-sha256']:
 p=pathlib.Path(argv[-1]); record(0,('SHA2-256('+str(p)+')= '+hashlib.sha256(p.read_bytes()).hexdigest()+'\n').encode())
if name=='kubectl':
 if argv[1:3]==['get','namespace']:
  ns=base/'namespace.json'
  if ns.exists():record(0,ns.read_bytes())
  if mutation in ('changed_deadline','backward_clock') and not (base/'deadline-mutated').exists():
   dp=pathlib.Path(os.environ['RUN_FAKE_RECEIPT'])/'pilot-deadline.json'; state0=json.loads(dp.read_text())
   if mutation=='changed_deadline':state0['deadline_monotonic_ns']+=1
   else:state0['started_monotonic_ns']+=1
   dp.write_text(json.dumps(state0,sort_keys=True,separators=(',',':'))+'\n');(base/'deadline-mutated').write_text('1')
  record(1,b'',b'Error from server (NotFound): namespaces "'+argv[3].encode()+b'" not found\n')
 if argv[1:2]==['label']:
  obj=json.loads(pathlib.Path(argv[argv.index('-f')+1]).read_text()); labels=obj.setdefault('metadata',{}).setdefault('labels',{})
  for value in argv:
   if value.startswith('axiom.axiom.dev/'):k,v=value.split('=',1);labels[k]=v
  record(0,emit(obj))
 if argv[1:2]==['create']:
  payload=sys.stdin.buffer.read() if argv[argv.index('-f')+1]=='-' else pathlib.Path(argv[argv.index('-f')+1]).read_bytes(); obj=json.loads(payload);meta=obj.setdefault('metadata',{});kind=obj.get('kind'); name_value=meta.get('name')
  if kind=='Namespace':meta.update({'uid':'synthetic-namespace-uid-001','resourceVersion':'101'});(base/'namespace.json').write_bytes(emit(obj))
  else:meta.update({'uid':'synthetic-'+str(kind).lower()+'-uid-001','resourceVersion':'201'})
  with (base/'creates.jsonl').open('a') as f:f.write(json.dumps({'kind':kind,'name':name_value,'payload_sha256':hashlib.sha256(payload).hexdigest(),'labels':meta.get('labels',{})},sort_keys=True,separators=(',',':'))+'\n')
  record(0,emit(obj),payload=payload)
 if argv[1:3]==['get','node']:
  record(0,emit({'metadata':{'name':'qa-node','uid':'qa-node-uid'},'status':{'conditions':[{'type':'Ready','status':'True'},{'type':'MemoryPressure','status':'False'},{'type':'DiskPressure','status':'False'},{'type':'PIDPressure','status':'False'}]}}))
 if argv[1:3]==['get','pod']:
  count=int((base/'restarts').read_text()) if (base/'restarts').exists() else 0
  if mutation=='wrong_restart_count' and (base/'pause-finished').exists() and not (base/'count-mutated').exists():count+=1;(base/'count-mutated').write_text('1')
  paused=os.environ.get('RUN_FAKE_PHASE_STATE')=='paused_not_ready' and (base/'server-paused').exists() and not (base/'server-resumed').exists()
  recovery_step=int((base/'recovery-step').read_text()) if (base/'recovery-step').exists() else 0
  pod_ready=not paused
  if os.environ.get('RUN_FAKE_PHASE_STATE')=='paused_not_ready' and (base/'server-resumed').exists() and recovery_step<3:
   recovery_step+=1;(base/'recovery-step').write_text(str(recovery_step));pod_ready=recovery_step>=3
   if recovery_step==1:count=max(0,count-1)
  server_image='asia-east1-docker.pkg.dev/axiom-502607/courier/sift-pilot-a605ae3-20261003@sha256:dfef76dca3496fe671b94260998c773fd18756827674550e4df34df15d577b15'
  snapshot={'metadata':{'name':argv[3],'namespace':argv[argv.index('-n')+1],'uid':'synthetic-pod-uid-001','ownerReferences':[]},'spec':{'nodeName':'qa-node','containers':[{'name':'server','image':server_image},{'name':'receiver','image':'asia-east1-docker.pkg.dev/axiom-502607/courier/sift-acceptance-runner@sha256:86442425d7574abb76d00005496e172857dd78b1427f8337be1d15e1ea7f6c74'},{'name':'control-helper','image':server_image}]},'status':{'phase':'Running','conditions':[{'type':'Ready','status':'True' if pod_ready else 'False'}],'containerStatuses':[{'name':'server','ready':pod_ready,'restartCount':count,'imageID':os.environ.get('RUN_FAKE_SERVER_IMAGE_ID','containerd://'+server_image)},{'name':'receiver','ready':True,'restartCount':0,'imageID':'containerd://asia-east1-docker.pkg.dev/axiom-502607/courier/sift-acceptance-runner@sha256:86442425d7574abb76d00005496e172857dd78b1427f8337be1d15e1ea7f6c74'},{'name':'control-helper','ready':True,'restartCount':0,'imageID':'containerd://'+server_image}]}}
  with (base/'pod-snapshots.jsonl').open('a') as f:f.write(json.dumps(snapshot,sort_keys=True,separators=(',',':'))+'\n')
  record(0,emit(snapshot))
 if argv[1:2]==['exec']:
  cmd=argv[argv.index('--')+1:]
  if len(argv)>2 and argv[2]=='-i':
   payload=sys.stdin.buffer.read()
   write(cmd[-1],payload);record(0,payload=payload)
  if cmd[:2]==['python3','/opt/sift-pilot/run.py']:
   inp=json.loads(read('/work/control/run-input.json'))
   if inp!=json.loads(os.environ['RUN_FAKE_RUN_INPUT']):record(97,err=b'runner input mismatch')
   runner=subprocess.run([sys.executable,os.environ['RUN_FAKE_SOURCE_RUNNER']],capture_output=True,text=True,timeout=35)
   record(runner.returncode,runner.stdout.encode(),runner.stderr.encode())
  if cmd[:2]==['python3','/opt/sift-pilot/server-control.py']:
   control=json.loads(read('/work/control/control-input.json'));req=json.loads(read('/work/control/request.json'))
   if {k:v for k,v in req.items() if k!='schema'}!={k:v for k,v in control.items() if k!='schema'}:record(97,err=b'control request mismatch')
   count=int((base/'restarts').read_text()) if (base/'restarts').exists() else 0;old=4100+count;action=req['action'];new=old if action=='pause' else old+1
   if action=='resume_restart':count+=1;(base/'restarts').write_text(str(count))
   if action=='pause':
    (base/'server-paused').write_text('1')
    if (base/'server-resumed').exists():(base/'server-resumed').unlink()
    (base/'recovery-step').write_text('0')
   if action=='resume_restart':(base/'server-resumed').write_text('1')
   prior_transitions=(base/'transitions.jsonl').read_text().splitlines() if (base/'transitions.jsonl').exists() else []
   if mutation=='wrong_restart_count' and action=='pause' and not prior_transitions:(base/'pause-finished').write_text('1')
   result={'schema':'faberline.sift-pilot.control-result.v1','descriptor_sha256':req['descriptor_sha256'],'pod_uid':req['pod_uid'],'server_container':'server','restart_index':req['restart_index'],'paced_seconds':req['paced_seconds'],'request_id':req['request_id'],'action':action,'old_pid':old,'new_pid':new,'gnu_binary_sha256':'18d1425eb740f65ac2eabe29e40b42f54a859aec8f204d8c6c1f4d3c6be13986','uid':65532,'ready':action=='resume_restart','ok':True}
   if mutation=='wrong_pod_uid' and not prior_transitions:result['pod_uid']='synthetic-wrong-pod-uid'
   if mutation=='wrong_restart_order' and not prior_transitions:result['restart_index']=2
   with (base/'transitions.jsonl').open('a') as f:f.write(json.dumps({'request':req,'control_input':control,'control_result':result,'restart_count_after':count},sort_keys=True,separators=(',',':'))+'\n')
   write('/work/control/control-result.json',emit(result));record(0)
  if cmd and cmd[0]=='/bin/cat':
   payload=read(cmd[1])
   if cmd[1]=='/work/control/request.json':
    try: request=json.loads(payload); source_req=json.loads((base/'source-current.json').read_text())
    except Exception: request={}; source_req={}
    with (base/'request-poll-observations.jsonl').open('a') as f:f.write(json.dumps({'request_id':request.get('request_id'),'action':request.get('action'),'restart_index':request.get('restart_index'),'source_current_id':source_req.get('request_id'),'monotonic_ns':time.monotonic_ns()},sort_keys=True,separators=(',',':'))+'\n')
   record(0,payload)
 record(97,err=('unlisted synthetic '+name+' argv: '+repr(argv)).encode())
if name=='gcloud':record(97,err=('unlisted synthetic gcloud argv: '+repr(argv)).encode())
if name=='openssl':record(97,err=('unlisted synthetic openssl argv: '+repr(argv)).encode())
record(97,err=('unlisted synthetic argv: '+repr(argv)).encode())
'''
compile(tool,'synthetic-provider-fake','exec')
runner_script=runroot/'source-owned-runner.py'
runner_script.write_text(r'''import hashlib,json,os,pathlib,shutil,sys,time,uuid
state=pathlib.Path(os.environ['RUN_FAKE_STATE']); files=state/'files'; events=state/'source-runner-events.jsonl'; current=state/'source-current.json'
def emit(x): return (json.dumps(x,sort_keys=True,separators=(',',':'))+'\n').encode()
def log(x):
 x['monotonic_ns']=time.monotonic_ns()
 with events.open('a') as f:f.write(json.dumps(x,sort_keys=True,separators=(',',':'))+'\n')
def wait_for_ack(request):
 started=time.monotonic_ns()
 current.write_bytes(emit(request)); (files/'request.json').write_bytes(emit(request)); log({'event':'source_request_written','request_id':request['request_id'],'action':request['action'],'restart_index':request['restart_index'],'paced_seconds':request['paced_seconds']})
 end=time.monotonic()+30.0; observed=[]
 while time.monotonic()<end:
  p=files/'ack.json'
  if p.is_file():
   try: ack=json.loads(p.read_bytes())
   except Exception: ack={}
   if ack.get('request_id')==request['request_id']:
    expected={k:v for k,v in request.items() if k!='schema'}
    if ack.get('schema')!='faberline.aw.sift-pilot.restart-ack.v1' or any(ack.get(k)!=v for k,v in expected.items()):
     log({'event':'same_id_ack_invalid','request_id':request['request_id']}); return False
    log({'event':'source_ack_matched','request_id':request['request_id'],'action':request['action'],'elapsed_ns':time.monotonic_ns()-started})
    # Leave request.json unchanged after completion; repeated observations cannot advance state.
    for _ in range(2):
     time.sleep(.01)
     if (files/'request.json').read_bytes()!=emit(request):
      log({'event':'source_request_changed_after_ack','request_id':request['request_id']}); return False
     log({'event':'unchanged_completed_request_observed','request_id':request['request_id']})
    return True
   if ack and ack.get('request_id') not in observed:
    observed.append(ack.get('request_id')); log({'event':'nonmatching_ack_observed','source_request_id':request['request_id'],'ack_request_id':ack.get('request_id')})
  time.sleep(.02)
 log({'event':'same_id_ack_timeout','request_id':request['request_id'],'nonmatching_ack_count':len(observed),'elapsed_ns':time.monotonic_ns()-started})
 return False
run_input=json.loads((files/'run-input.json').read_bytes())
if run_input!=json.loads(os.environ['RUN_FAKE_RUN_INPUT']):
 print('synthetic source runner input mismatch',file=sys.stderr); raise SystemExit(97)
D=json.loads(os.environ['RUN_FAKE_SOURCE_IDENTITY']); pod=D['pod_uid']; ds=D['descriptor_sha256']; pid=4100; first_request_id=None
for index,pace in ((1,0),(2,900)):
 for action in ('pause','resume_restart'):
  request={'schema':'faberline.sift-pilot.restart-request.v1','descriptor_sha256':ds,'pod_uid':pod,'server_container':'server','restart_index':index,'paced_seconds':pace,'request_id':uuid.uuid4().hex,'action':action}
  if os.environ.get('RUN_FAKE_MUTATION')=='replayed_request_id_changed_payload' and index==1 and action=='resume_restart': request['request_id']=first_request_id
  if first_request_id is None:first_request_id=request['request_id']
  if not wait_for_ack(request):
   (state/'source-runner-observation.json').write_text(json.dumps({'terminal':'waiting_for_matching_ack','requests_emitted':sum(1 for _ in events.open()) if events.exists() else 0,'packet_emitted':False,'run_result_emitted':False},sort_keys=True,separators=(',',':'))+'\n')
   print('source runner timed out waiting for same-ID ACK',file=sys.stderr); raise SystemExit(23)
  pid += 1 if action=='resume_restart' else 0
run_result=json.loads(os.environ['RUN_FAKE_RUN_RESULT'])
shutil.copyfile(os.environ['RUN_FAKE_EVIDENCE'],files/'evidence.tar.gz')
(files/'run-result.json').write_bytes(emit(run_result))
(state/'source-runner-observation.json').write_text(json.dumps({'terminal':'completed','requests_emitted':4,'packet_emitted':True,'run_result_emitted':True,'artifact_index_emitted':False,'compressed_packet_bytes':pathlib.Path(os.environ['RUN_FAKE_EVIDENCE']).stat().st_size},sort_keys=True,separators=(',',':'))+'\n')
print('source runner completed four same-ID ACK exchanges')
''');runner_script.chmod(0o700)
compile(runner_script.read_text(),str(runner_script),'exec')
for name in ('kubectl','gcloud','openssl'):
 p=binpath/name;p.write_text(tool);p.chmod(0o700)
import base64,copy,datetime,gzip,io,random,shutil,tarfile,uuid
D=json.loads(desc.read_text()); ds=(rec/'descriptor.sha256').read_text().strip(); render=json.loads((rec/'render-output.json').read_text()); podname=D['resources']['pod']; ns='sift-pilot-'+D['run_id']; acquisition=json.loads((rec/'controller-runtime-authorization.json').read_text())['namespace']['acquisition_id']; uid='synthetic-namespace-uid-001'; pod_uid='synthetic-pod-uid-001'; owner_labels={'axiom.axiom.dev/acceptance-owner':'gcp-operator-acceptance','axiom.axiom.dev/acceptance-project':D['target']['project_id'],'axiom.axiom.dev/acceptance-run-id':D['run_id'],'axiom.axiom.dev/acceptance-acquisition-id':acquisition}; sha=lambda b:hashlib.sha256(b).hexdigest(); gnu=D['image']['gnu_binary_sha256']; digest=D['image']['digest']; source=D['source_commit']; observed='2026-10-05T00:00:00Z'
namespace_fixture={'apiVersion':'v1','kind':'Namespace','metadata':{'name':ns,'uid':uid,'resourceVersion':'101','labels':owner_labels}}
pod_fixture={'apiVersion':'v1','kind':'Pod','metadata':{'name':podname,'namespace':ns,'uid':pod_uid,'resourceVersion':'201','labels':{'app':'sift-pilot'},'ownerReferences':[]},'spec':{'nodeName':'qa-node'},'status':{'phase':'Running','conditions':[{'type':'Ready','status':'True'}],'containerStatuses':[{'name':'server','ready':True,'restartCount':2},{'name':'receiver','ready':True,'restartCount':0},{'name':'control-helper','ready':True,'restartCount':0}]}}
run_input={'schema':'faberline.aw.sift-pilot.run-input.v1','phase':'load','descriptor_sha256':ds,'source_commit':source,'main_image_digest':digest,'pod_uid':pod_uid,'paced_seconds':0,'items_per_second':100,'load_seconds':1800,'expected_items':180000,'restart_seconds':[0,900],'paths':{'run_input':'/work/control/run-input.json','run_result':'/work/control/run-result.json','request':'/work/control/request.json','ack':'/work/control/ack.json','control_input':'/work/control/control-input.json','control_result':'/work/control/control-result.json','artifact_root':'/work/artifacts/'}}
chains=[]; pid=4100
for index,paced in ((1,0),(2,900)):
 pause_id=uuid.uuid5(uuid.NAMESPACE_URL,ds+':pause:'+str(index)).hex; resume_id=uuid.uuid5(uuid.NAMESPACE_URL,ds+':resume:'+str(index)).hex; old=pid; pause={'schema':'faberline.sift-pilot.restart-request.v1','descriptor_sha256':ds,'pod_uid':pod_uid,'server_container':'server','restart_index':index,'paced_seconds':paced,'request_id':pause_id,'action':'pause'}; pause_result={'schema':'faberline.sift-pilot.control-result.v1',**{k:v for k,v in pause.items() if k!='schema'},'old_pid':old,'new_pid':old,'gnu_binary_sha256':gnu,'uid':65532,'ready':False,'ok':True}; pause_ack={'schema':'faberline.aw.sift-pilot.restart-ack.v1',**{k:v for k,v in pause_result.items() if k!='schema'},'container_restart_count':index-1,'observed_at':observed,'ok':True}; resumed=old+1; resume={'schema':'faberline.sift-pilot.restart-request.v1','descriptor_sha256':ds,'pod_uid':pod_uid,'server_container':'server','restart_index':index,'paced_seconds':paced,'request_id':resume_id,'action':'resume_restart'}; resume_result={'schema':'faberline.sift-pilot.control-result.v1',**{k:v for k,v in resume.items() if k!='schema'},'old_pid':old,'new_pid':resumed,'gnu_binary_sha256':gnu,'uid':65532,'ready':True,'ok':True}; resume_ack={'schema':'faberline.aw.sift-pilot.restart-ack.v1',**{k:v for k,v in resume_result.items() if k!='schema'},'container_restart_count':index,'observed_at':observed,'ok':True}; chains.append({'restart_index':index,'paced_seconds':paced,'pause':{'request':pause,'control_input':{'schema':'faberline.sift-pilot.control-input.v1',**{k:v for k,v in pause.items() if k!='schema'}},'control_result':pause_result,'ack':pause_ack},'collector_timeout_and_durable_buffer_proved_before_resume':True,'pause_request_poll':{'same_completed_payload_observations':2,'canonical_sha256':sha(json.dumps(pause,sort_keys=True,separators=(',',':')).encode()),'helper_actions':1,'restart_count_advances_before_resume':0,'request_file_removed':False},'resume':{'request':resume,'control_input':{'schema':'faberline.sift-pilot.control-input.v1',**{k:v for k,v in resume.items() if k!='schema'}},'control_result':resume_result,'ack':resume_ack}});pid=resumed
synthetic_files={}
def add_synthetic(path,value): synthetic_files[path]=value if isinstance(value,bytes) else (json.dumps(value,sort_keys=True,separators=(',',':'),ensure_ascii=False)+'\n').encode()
for name in ('plan.json','permissions.json','native-records.json','control-state.json','deliveries.json','scenario.json','scenario-result.json'):
 add_synthetic(name,{'schema':'synthetic-safe-evidence.v1','name':name,'production_accepted':False})
source_payload=base64.b64encode(random.Random(73051).randbytes(1200000)).decode('ascii')
add_synthetic('source.jsonl',(json.dumps({'synthetic_payload_base64':source_payload,'synthetic_verifier_case':'valid'},sort_keys=True,separators=(',',':'))+'\n').encode());add_synthetic('verified.jsonl',b'{\"synthetic\":true}\n');add_synthetic('condition-times.jsonl',b'{\"synthetic\":true}\n');add_synthetic('readback.sqlite',b'SQLite format 3\x00SYNTHETIC')
read_gzip=io.BytesIO()
with gzip.GzipFile(fileobj=read_gzip,mode='wb',filename='',mtime=0) as stream: stream.write(b'{\"sequence\":0,\"synthetic\":true}\n')
add_synthetic('read-responses.jsonl.gz',read_gzip.getvalue())
for n in range(1800): add_synthetic('inputs/'+format(n,'06d')+'.json',{'sequence':n,'paced_seconds':0,'synthetic':True})
for n in range(6): add_synthetic('native-checkpoints/'+format(n,'02d')+'.json',{'checkpoint':n,'synthetic':True})
for c in chains:
 i=c['restart_index']
 for action in ('pause','resume'):
  entry=c[action]
  for kind in ('request','ack'): add_synthetic('control/'+str(i)+'-'+('resume_restart' if action=='resume' else 'pause')+'-'+kind+'.json',entry[kind])
for n in range(6): add_synthetic('collector-'+str(1700000000000000000+n)+'.json',{'returncode':0,'stdout':'SYNTHETIC','stderr':'','index':n})
file_index=[{'relative_path':name,'sha256':sha(content),'bytes':len(content)} for name,content in sorted(synthetic_files.items())]
artifact_index={'schema':'faberline.aw.sift-pilot.artifact-index.v1','descriptor_sha256':ds,'source_commit':source,'main_image_digest':digest,'files':[]}
artifact_index_bytes=b'';artifact_index_sha=None
tar_buffer=io.BytesIO()
verify_manifest={'schema':'faberline.sift-pilot.evidence-manifest.v1','descriptor_sha256':ds,'source_commit':source,'main_image_digest':digest,'files':file_index}
def ustar_header(name,size):
 info=tarfile.TarInfo(name);info.size=size;info.mode=0o600;info.uid=0;info.gid=0;info.mtime=0;return info
with gzip.GzipFile(fileobj=tar_buffer,mode='wb',filename='',mtime=0,compresslevel=1) as gz:
 with tarfile.open(fileobj=gz,mode='w',format=tarfile.USTAR_FORMAT) as archive:
  manifest_bytes=json.dumps(verify_manifest,sort_keys=True,separators=(',',':'),ensure_ascii=False,allow_nan=False).encode()
  archive.addfile(ustar_header('manifest.json',len(manifest_bytes)),io.BytesIO(manifest_bytes))
  for name,content in sorted(synthetic_files.items()): archive.addfile(ustar_header(name,len(content)),io.BytesIO(content))
evidence_bytes=tar_buffer.getvalue();outer_artifact={'relative_path':'evidence.tar.gz','sha256':sha(evidence_bytes),'bytes':len(evidence_bytes)}
artifact_index={'schema':'faberline.aw.sift-pilot.artifact-index.v1','descriptor_sha256':ds,'source_commit':source,'main_image_digest':digest,'files':[outer_artifact]}
artifact_index_bytes=(json.dumps(artifact_index,sort_keys=True,separators=(',',':'),ensure_ascii=False)+'\n').encode();artifact_index_sha=sha(artifact_index_bytes)
run_result={'schema':'faberline.aw.sift-pilot.run-output.v1','phase':'load','descriptor_sha256':ds,'source_commit':source,'main_image_digest':digest,'production_accepted':False,'sent_items':180000,'artifacts':[outer_artifact]}
fixture={'namespace':namespace_fixture,'pod_snapshots':[{**pod_fixture,'status':{**pod_fixture['status'],'containerStatuses':[{'name':'server','ready':True,'restartCount':n},{'name':'receiver','ready':True,'restartCount':0},{'name':'control-helper','ready':True,'restartCount':0}]}} for n in (0,1,2)],'gnu_binary_proof':{'sha256':gnu,'uid':65532,'command':'/usr/local/bin/sift serve'},'runner_input':run_input,'runner_result':run_result,'restart_chains':chains,'evidence_files_count':len(file_index),'artifact_index':artifact_index,'evidence_tar_sha256':outer_artifact['sha256'],'evidence_tar_bytes':outer_artifact['bytes'],'expected_safe_run_receipt':{'artifact_index_sha256':artifact_index_sha,'artifact_count':1},'assertions':['source owns UUID4 request IDs and waits for same-ID ACK','pause Ready=False retains Pod/Node UID and prior restart count','resume recovery progresses through delayed not-ready count then exact ready count','paced_seconds 0 then 900','runner reports exactly 180000 items and production_accepted false','one compressed evidence packet is over 1 MiB and under 512 MiB','host creates the five-field index with one packet row','all run calls fit original 5400-second monotonic deadline']}
fixture_ok=([x['paced_seconds'] for x in chains]==[0,900] and [x['restart_index'] for x in chains]==[1,2] and len({c['pause']['request']['request_id'] for c in chains}|{c['resume']['request']['request_id'] for c in chains})==4 and [c['pause']['ack']['container_restart_count'] for c in chains]==[0,1] and [c['resume']['ack']['container_restart_count'] for c in chains]==[1,2] and [p['status']['containerStatuses'][0]['restartCount'] for p in fixture['pod_snapshots']]==[0,1,2] and fixture['namespace']['metadata']['labels']==owner_labels and fixture['runner_result']['sent_items']==180000 and fixture['runner_result']['artifacts'][0]['relative_path']=='evidence.tar.gz' and len(fixture['runner_result']['artifacts'])==1 and fixture['runner_result']['artifacts'][0]['sha256']==sha(evidence_bytes) and len(file_index)==1832 and all(len(c['pause']['request']['request_id'])==32 and '-' not in c['pause']['request']['request_id'] and len(c['resume']['request']['request_id'])==32 and '-' not in c['resume']['request']['request_id'] and c['pause']['ack']['schema']=='faberline.aw.sift-pilot.restart-ack.v1' and c['resume']['ack']['schema']=='faberline.aw.sift-pilot.restart-ack.v1' for c in chains) and all(c['pause_request_poll']['same_completed_payload_observations']>1 and c['pause_request_poll']['helper_actions']==1 and c['pause_request_poll']['request_file_removed'] is False for c in chains))
if not fixture_ok:
 print('fixture mismatch',{'pace':[x['paced_seconds'] for x in chains],'indexes':[c['restart_index'] for c in chains],'unique_ids':len({c['pause']['request']['request_id'] for c in chains}|{c['resume']['request']['request_id'] for c in chains}),'pause_counts':[c['pause']['ack']['container_restart_count'] for c in chains],'resume_counts':[c['resume']['ack']['container_restart_count'] for c in chains],'snapshots':[p['status']['containerStatuses'][0]['restartCount'] for p in fixture['pod_snapshots']],'namespace_labels':fixture['namespace']['metadata']['labels']==owner_labels,'sent':fixture['runner_result']['sent_items'],'artifact':fixture['runner_result']['artifacts'][0]['relative_path'],'art_count':len(fixture['runner_result']['artifacts']),'artifact_hash':fixture['runner_result']['artifacts'][0]['sha256']==sha(evidence_bytes),'file_count':len(file_index),'polls':[(c['pause_request_poll']['same_completed_payload_observations'],c['pause_request_poll']['helper_actions'],c['pause_request_poll']['request_file_removed']) for c in chains],'id_schemas':[(len(c['pause']['request']['request_id']),len(c['resume']['request']['request_id']),c['pause']['ack']['schema'],c['resume']['ack']['schema']) for c in chains],'single':len(fixture['runner_result']['artifacts'])==1,'outerbytes':outer_artifact['bytes'],'file_count_ok':len(file_index)==1832,'prod':fixture['runner_result']['production_accepted']})
assert fixture_ok, 'synthetic run oracle is incomplete'
actual_root=runroot/'actual-cli-cost-handshake';shutil.copytree(root,actual_root)
root=actual_root;rec=root/'receipts';art=root/'artifacts';desc=root/'descriptor.json';private=root/'private';obs=root/'observations';data=private/'data'
private_map_path=private/'private-input-map.json';private_map_value=json.loads(private_map_path.read_text());private_map_value['trial-credentials']['data_dir']=str(data);private_map_path.write_text(json.dumps(private_map_value,sort_keys=True,separators=(',',':'))+'\n');private_map_path.chmod(0o600)
configured_rows=json.loads(config.read_text())
for configured in configured_rows:
 if configured['argv'][0]=='openssl':configured['argv'][-1]=str(data/'leaf')
for configured_argv,_ in allowed:
 if configured_argv[0]=='openssl':configured_argv[-1]=str(data/'leaf')
config.write_text(json.dumps(configured_rows,separators=(',',':')))
deadline_path=rec/'pilot-deadline.json';observation_path=rec/'cost-observation.json';main_cost_path=rec/'controller-cost-inputs.json';main_cost=json.loads(main_cost_path.read_text());main_cost.pop('observation_binding',None);main_cost_path.write_text(json.dumps(main_cost,sort_keys=True,separators=(',',':'))+'\n');main_cost_path.chmod(0o600)
for stale in (deadline_path,observation_path):
 if stale.exists():stale.unlink()
main_handshake={'actual_cli_runtime_facts_bootstrap':None,'actual_cli_first_observation':None,'actual_cli_bound_retry':None,'same_deadline_file_identity':False}
seed_root=runroot/'seed-admission-positive';shutil.copytree(root,seed_root)
env=os.environ.copy();env['PATH']=str(binpath)+os.pathsep+env['PATH'];env['SIFT_PILOT_PRIVATE_ROOT']=str(private);env['RUN_FAKE_LOG']=str(log);env['RUN_FAKE_ALLOWED']=str(config);env['RUN_FAKE_STATE']=str(state);env['RUN_FAKE_RECEIPT']=str(rec);env['RUN_FAKE_RUN_INPUT']=json.dumps(run_input,sort_keys=True,separators=(',',':'));env['RUN_FAKE_RUN_RESULT']=json.dumps(run_result,sort_keys=True,separators=(',',':'))+'\n';env['RUN_FAKE_EVIDENCE']=str(runroot/'evidence.tar.gz');env['RUN_FAKE_SOURCE_RUNNER']=str(runner_script);env['RUN_FAKE_SOURCE_IDENTITY']=json.dumps({'descriptor_sha256':ds,'pod_uid':pod_uid},sort_keys=True,separators=(',',':'));env['RUN_FAKE_PHASE_STATE']='paused_not_ready';(runroot/'evidence.tar.gz').write_bytes(evidence_bytes)
for name in ('kubectl','gcloud','openssl','docker','terraform'):
 expected=str((binpath if name in ('kubectl','gcloud','openssl') else T/'bin')/name)
 if shutil.which(name,path=env['PATH'])!=expected: raise AssertionError('synthetic PATH command binding mismatch: '+name)
if shutil.which('python3',path=env['PATH'])!=str(T/'python-runtime'/'python3'): raise AssertionError('compatible runtime interpreter PATH binding mismatch')
command=[str(entry_path),'run','--descriptor',str(desc),'--receipt-dir',str(rec),'--artifact-dir',str(art)]
# Start with no cost input. The real main must persist facts under the same
# authority and original deadline before cost qualification can begin.
bootstrap_cost_template=main_cost
main_cost_path.unlink(missing_ok=True)
pre_spawn_clock=time.monotonic_ns();child_clock=int(subprocess.check_output([sys.executable,'-c','import time;print(time.monotonic_ns())'],text=True).strip());post_probe_clock=time.monotonic_ns()
bootstrap_proc=subprocess.run(command,capture_output=True,text=True,env=env)
bootstrap_calls=[json.loads(x) for x in log.read_text().splitlines()] if log.exists() else []
bootstrap_facts_path=rec/'runtime-facts.json';bootstrap_facts=json.loads(bootstrap_facts_path.read_bytes()) if bootstrap_facts_path.is_file() and not bootstrap_facts_path.is_symlink() else None
bootstrap_deadline=json.loads(deadline_path.read_bytes()) if deadline_path.is_file() else None
bootstrap_stat=deadline_path.stat() if deadline_path.is_file() else None
bootstrap_expected_prefix=[x[0] for x in allowed[:5]]
bootstrap_prefix_ok=len(bootstrap_calls)==5 and all(x['argv']==argv and x['returncode']==0 for x,argv in zip(bootstrap_calls,bootstrap_expected_prefix))
bootstrap_cost_required=bootstrap_proc.returncode==1 and 'cost-input-required' in bootstrap_proc.stderr and bootstrap_prefix_ok and bootstrap_facts is not None and bootstrap_deadline is not None and set(bootstrap_facts)=={'schema','descriptor_sha256','authorization_sha256','target_sha256','observed_at','node','machine_type','boot_disk','deadline','response_sha256'} and bootstrap_facts.get('schema')=='faberline.aw.sift-pilot.runtime-facts.v1' and bootstrap_facts.get('deadline')=={'started_monotonic_ns':bootstrap_deadline.get('started_monotonic_ns'),'deadline_monotonic_ns':bootstrap_deadline.get('deadline_monotonic_ns')} and bootstrap_deadline.get('deadline_monotonic_ns')-bootstrap_deadline.get('started_monotonic_ns')==5_400_000_000_000 and not any(x['argv'][0:2]==['kubectl','create'] or x['argv'][0:2]==['gcloud','container'] and 'create' in x['argv'] for x in bootstrap_calls)
main_handshake['actual_cli_runtime_facts_bootstrap']={'exit':bootstrap_proc.returncode,'stderr':bootstrap_proc.stderr,'provider_call_count':len(bootstrap_calls),'call_prefix':[{'argv':x['argv'],'exit':x['returncode'],'stdout_sha256':x['stdout_sha256']} for x in bootstrap_calls],'five_read_prefix_valid':bootstrap_prefix_ok,'facts':bootstrap_facts,'facts_path_mode':oct(stat.S_IMODE(bootstrap_facts_path.stat().st_mode)) if bootstrap_facts_path.exists() else None,'deadline':bootstrap_deadline,'cost_input_absent_before_call':True,'facts_to_cost_main_pipeline_ready':bootstrap_cost_required,'mutations':sum(1 for x in bootstrap_calls if x['argv'][0:2] in (['kubectl','create'],['kubectl','apply']))}
if bootstrap_cost_required:
 bootstrap_cost_template['machine_type']=bootstrap_facts['machine_type'];bootstrap_cost_template['boot_disk']=bootstrap_facts['boot_disk'];bootstrap_cost_template.pop('observation_binding',None)
 main_cost_path.write_text(json.dumps(bootstrap_cost_template,sort_keys=True,separators=(',',':'))+'\n');main_cost_path.chmod(0o600)
 main_handshake['actual_cli_runtime_facts_bootstrap']['derived_cost_inputs']={'machine_type':bootstrap_cost_template['machine_type'],'boot_disk':bootstrap_cost_template['boot_disk'],'matches_facts':bootstrap_cost_template['machine_type']==bootstrap_facts['machine_type'] and bootstrap_cost_template['boot_disk']==bootstrap_facts['boot_disk']}
 log.write_text('')
else:
 main_handshake['actual_cli_runtime_facts_bootstrap']['facts_to_cost_main_pipeline_ready']=False
first_proc=subprocess.run(command,capture_output=True,text=True,env=env)
first_calls=[json.loads(x) for x in log.read_text().splitlines()] if log.exists() else [];first_admission_calls=[x for x in first_calls if x['argv'] in [a for a,_ in allowed]]
first_deadline=json.loads(deadline_path.read_text()) if deadline_path.is_file() else None;first_stat=deadline_path.stat() if deadline_path.is_file() else None
first_receipt=json.loads(observation_path.read_text()) if observation_path.is_file() else None
if first_proc.returncode==1 and 'cost observation ready for controller review' in first_proc.stderr and first_receipt:
 cost_value=json.loads(main_cost_path.read_text());cost_value['observation_binding']=first_receipt['controller_binding'];main_cost_path.write_text(json.dumps(cost_value,sort_keys=True,separators=(',',':'))+'\n');main_cost_path.chmod(0o600)
 main_handshake['actual_cli_first_observation']={'exit':first_proc.returncode,'stderr':first_proc.stderr,'reads':len(first_admission_calls),'provider_call_count':len(first_calls),'provider_exit_97':sum(x['returncode']==97 for x in first_calls),'deadline':first_deadline,'same_bootstrap_deadline_values':first_deadline==bootstrap_deadline,'same_bootstrap_deadline_file_identity':bool(bootstrap_stat and first_stat and bootstrap_stat.st_dev==first_stat.st_dev and bootstrap_stat.st_ino==first_stat.st_ino),'receipt_mode':oct(stat.S_IMODE(observation_path.stat().st_mode)),'receipt_binding':first_receipt['controller_binding'],'pre_spawn_clock_ns':pre_spawn_clock,'child_clock_ns':child_clock,'post_probe_clock_ns':post_probe_clock,'interpreter':sys.executable,'entry_argv':command,'deadline_file_identity':{'device':first_stat.st_dev,'inode':first_stat.st_ino} if first_stat else None}
 shutil.rmtree(seed_root);shutil.copytree(root,seed_root)
 log.write_text('')
 proc=subprocess.run(command,capture_output=True,text=True,env=env)
 second_deadline=json.loads(deadline_path.read_text()) if deadline_path.is_file() else None;second_stat=deadline_path.stat() if deadline_path.is_file() else None
 main_handshake['actual_cli_bound_retry']={'exit':proc.returncode,'stderr':proc.stderr,'deadline':second_deadline,'deadline_file_identity':{'device':second_stat.st_dev,'inode':second_stat.st_ino} if second_stat else None,'same_deadline_file_identity':bool(first_stat and second_stat and first_stat.st_dev==second_stat.st_dev and first_stat.st_ino==second_stat.st_ino),'same_deadline_values':first_deadline==second_deadline}
 main_handshake['same_deadline_file_identity']=bool(main_handshake['actual_cli_bound_retry']['same_deadline_file_identity'] and main_handshake['actual_cli_first_observation']['same_bootstrap_deadline_file_identity'] and main_handshake['actual_cli_first_observation']['same_bootstrap_deadline_values'])
else:
 proc=first_proc;main_handshake['actual_cli_first_observation']={'exit':first_proc.returncode,'stderr':first_proc.stderr,'reads':len(first_admission_calls),'deadline':first_deadline,'receipt_exists':bool(first_receipt),'provider_exit_97':sum(x['returncode']==97 for x in first_calls),'interpreter':sys.executable,'entry_argv':command}
runner_observation_path=state/'source-runner-observation.json'
runner_wait_deadline=time.monotonic()+7
while not runner_observation_path.exists() and time.monotonic()<runner_wait_deadline: time.sleep(.05)
calls=[json.loads(x) for x in log.read_text().splitlines()] if log.exists() else []
source_events=[json.loads(x) for x in (state/'source-runner-events.jsonl').read_text().splitlines()] if (state/'source-runner-events.jsonl').exists() else []
host_request_overwrites=[json.loads(x) for x in (state/'host-request-overwrites.jsonl').read_text().splitlines()] if (state/'host-request-overwrites.jsonl').exists() else []
ack_observations=[json.loads(x) for x in (state/'ack-observations.jsonl').read_text().splitlines()] if (state/'ack-observations.jsonl').exists() else []
request_poll_observations=[json.loads(x) for x in (state/'request-poll-observations.jsonl').read_text().splitlines()] if (state/'request-poll-observations.jsonl').exists() else []
source_runner_observation=json.loads(runner_observation_path.read_text()) if runner_observation_path.is_file() else None
source_runner_calls=[x for x in calls if x['argv'][0:2]==['kubectl','exec'] and len(x['argv'])>5 and x['argv'][x['argv'].index('--')+1:x['argv'].index('--')+3]==['python3','/opt/sift-pilot/run.py']]
deadline_path=rec/'pilot-deadline.json';deadline=json.loads(deadline_path.read_text()) if deadline_path.is_file() else None
receipt_names=sorted(x.name for x in rec.iterdir());artifact_names=sorted(x.name for x in art.iterdir())
expected_reads=[x[0] for x in allowed]; actual_reads=[x['argv'] for x in calls]
admission_calls=[x for x in calls if x['argv'] in expected_reads]
owned_sequence=[x['argv'] for x in calls if len(x['argv'])>1 and x['argv'][1] in ('create','apply','patch','delete','exec','wait')]
terminal_receipts=[n for n in receipt_names if n in ('pilot-run-receipt.json','run-receipt.json','run-result.json','artifact-index.json')]
creates=[json.loads(x) for x in (state/'creates.jsonl').read_text().splitlines()] if (state/'creates.jsonl').exists() else []
transitions=[json.loads(x) for x in (state/'transitions.jsonl').read_text().splitlines()] if (state/'transitions.jsonl').exists() else []
pod_snapshots=[json.loads(x) for x in (state/'pod-snapshots.jsonl').read_text().splitlines()] if (state/'pod-snapshots.jsonl').exists() else []
safe_run_receipt=json.loads((rec/'pilot-run-receipt.json').read_text()) if (rec/'pilot-run-receipt.json').is_file() else None
runtime_calls=[x for x in calls if x['argv'] not in expected_reads]
callback_calls=[x['argv'] for x in runtime_calls if len(x['argv'])>3 and x['argv'][0:2]==['kubectl','exec'] and x['argv'][x['argv'].index('--')+1:x['argv'].index('--')+3]==['python3','/opt/sift-pilot/server-control.py']]
runner_calls=[x['argv'] for x in runtime_calls if len(x['argv'])>3 and x['argv'][0:2]==['kubectl','exec'] and x['argv'][x['argv'].index('--')+1:x['argv'].index('--')+3]==['python3','/opt/sift-pilot/run.py']]
poll_calls=[x['argv'] for x in runtime_calls if len(x['argv'])>3 and x['argv'][0:2]==['kubectl','exec'] and x['argv'][x['argv'].index('--')+1:x['argv'].index('--')+3]==['/bin/cat','/work/control/request.json']]
request_ids=[x['request']['request_id'] for x in transitions]
observed_restart_counts=[p['status']['containerStatuses'][0]['restartCount'] for p in pod_snapshots]
snapshot_states=[(next((c['status'] for c in p['status'].get('conditions',[]) if c.get('type')=='Ready'),None),next((x.get('ready') for x in p['status'].get('containerStatuses',[]) if x.get('name')=='server'),None),next((x.get('restartCount') for x in p['status'].get('containerStatuses',[]) if x.get('name')=='server'),None)) for p in pod_snapshots]
required_phase_states=[('True',True,0),('False',False,0),('False',False,0),('False',False,1),('True',True,1),('False',False,1),('False',False,1),('False',False,2),('True',True,2)]
phase_state_cursor=0
for snapshot_state in snapshot_states:
 if phase_state_cursor<len(required_phase_states) and snapshot_state==required_phase_states[phase_state_cursor]: phase_state_cursor+=1
semantic_snapshot_states=phase_state_cursor==len(required_phase_states) and bool(pod_snapshots) and all(p['metadata']['uid']==pod_uid and p['spec']['nodeName']=='qa-node' and all(x['ready'] is True for x in p['status']['containerStatuses'] if x['name'] in ('receiver','control-helper')) and p['status']['containerStatuses'][0].get('imageID','').endswith('@sha256:'+digest.split(':',1)[1]) for p in pod_snapshots)
expected_create_kinds=['Namespace','ConfigMap','Secret','ResourceQuota','NetworkPolicy','Pod']
approved_node_uid=json.loads((rec/'controller-runtime-authorization.json').read_text())['node']['uid']
namespace_absence_calls=[x for x in calls if x['argv'][:3]==['kubectl','get','namespace'] and x['returncode']==1 and 'NotFound' in x['stderr']]
phase_root=runroot/'source-readiness-probe';shutil.copytree(seed_root,phase_root);phase_rec=phase_root/'receipts';phase_art=phase_root/'artifacts';phase_private=phase_root/'private';phase_obs=phase_root/'observations';phase_state=runroot/'source-readiness-state';phase_state.mkdir(mode=0o700);(phase_state/'files').mkdir(mode=0o700)
phase_map=phase_private/'private-input-map.json';phase_map_data=json.loads(phase_map.read_text());phase_map_data['trial-credentials']['data_dir']=str(phase_private/'data');phase_map.write_text(json.dumps(phase_map_data,sort_keys=True,separators=(',',':'))+'\n');phase_map.chmod(0o600)
phase_allowed=[]
for phase_argv,phase_response in allowed:
 phase_argv=list(phase_argv)
 if phase_argv[0]=='openssl':phase_argv[-1]=str(phase_private/'data'/'leaf')
 phase_allowed.append({'argv':phase_argv,'response':str(phase_obs/phase_response)})
phase_config=phase_state/'allowed.json';phase_config.write_text(json.dumps(phase_allowed,separators=(',',':')));phase_log=phase_state/'calls.jsonl';phase_env=env.copy();phase_env.update({'RUN_FAKE_LOG':str(phase_log),'RUN_FAKE_ALLOWED':str(phase_config),'RUN_FAKE_STATE':str(phase_state),'RUN_FAKE_RECEIPT':str(phase_rec),'SIFT_PILOT_PRIVATE_ROOT':str(phase_private),'RUN_FAKE_PHASE_STATE':'paused_not_ready'})
phase_command=[str(entry_path),'run','--descriptor',str(phase_root/'descriptor.json'),'--receipt-dir',str(phase_rec),'--artifact-dir',str(phase_art)];phase_proc=subprocess.run(phase_command,capture_output=True,text=True,env=phase_env);phase_observation_path=phase_state/'source-runner-observation.json';phase_wait_deadline=time.monotonic()+7
while not phase_observation_path.exists() and time.monotonic()<phase_wait_deadline: time.sleep(.05)
phase_calls=[json.loads(x) for x in phase_log.read_text().splitlines()] if phase_log.exists() else [];phase_pods=[json.loads(x) for x in (phase_state/'pod-snapshots.jsonl').read_text().splitlines()] if (phase_state/'pod-snapshots.jsonl').exists() else [];phase_transitions=[json.loads(x) for x in (phase_state/'transitions.jsonl').read_text().splitlines()] if (phase_state/'transitions.jsonl').exists() else [];phase_events=[json.loads(x) for x in (phase_state/'source-runner-events.jsonl').read_text().splitlines()] if (phase_state/'source-runner-events.jsonl').exists() else [];phase_overwrites=[json.loads(x) for x in (phase_state/'host-request-overwrites.jsonl').read_text().splitlines()] if (phase_state/'host-request-overwrites.jsonl').exists() else [];phase_acks=[json.loads(x) for x in (phase_state/'ack-observations.jsonl').read_text().splitlines()] if (phase_state/'ack-observations.jsonl').exists() else [];phase_runner_observation=json.loads(phase_observation_path.read_text()) if phase_observation_path.is_file() else None;phase_callbacks=[x for x in phase_calls if x['argv'][0:2]==['kubectl','exec'] and len(x['argv'])>5 and x['argv'][x['argv'].index('--')+1:x['argv'].index('--')+3]==['python3','/opt/sift-pilot/server-control.py']];phase_ack_writes=[x for x in phase_calls if x['argv'][0:3]==['kubectl','exec','-i'] and x['argv'][-1]=='/work/control/ack.json']
runtime_positive=bool(proc.returncode==0 and len(admission_calls)==19 and [x['argv'] for x in admission_calls]==expected_reads and all(x['returncode']==0 for x in admission_calls) and len(namespace_absence_calls)==1 and all(x['returncode'] in (0,1) and x['returncode']!=97 for x in calls) and [x['kind'] for x in creates]==expected_create_kinds and all(all(x['labels'].get(k)==v for k,v in owner_labels.items()) for x in creates) and len(runner_calls)==1 and len(callback_calls)==4 and len(poll_calls)>=4 and len(transitions)==4 and len(set(request_ids))==4 and all(len(x)==32 and all(c in '0123456789abcdef' for c in x) for x in request_ids) and [x['request']['action'] for x in transitions]==['pause','resume_restart','pause','resume_restart'] and [x['request']['paced_seconds'] for x in transitions]==[0,0,900,900] and [x['restart_count_after'] for x in transitions]==[0,1,1,2] and semantic_snapshot_states and safe_run_receipt is not None and safe_run_receipt['schema']=='faberline.aw.sift-pilot.run-receipt.v1' and safe_run_receipt['descriptor_sha256']==ds and safe_run_receipt['source_commit']==source and safe_run_receipt['run_id']==D['run_id'] and safe_run_receipt['namespace_uid']==uid and safe_run_receipt['pod_uid']==pod_uid and safe_run_receipt['node_uid']==approved_node_uid and safe_run_receipt['artifact_index_sha256']==artifact_index_sha and safe_run_receipt['artifact_count']==len(artifact_index['files']) and safe_run_receipt['restart_chains']==2 and safe_run_receipt['container_restarts']==2 and safe_run_receipt['sent_items']==180000 and safe_run_receipt['production_accepted'] is False and deadline is not None and deadline['deadline_monotonic_ns']-deadline['started_monotonic_ns']==5400000000000)
runtime_image_positive_results=[]
image_identity=json.loads(pathlib.Path('/private/tmp/aw-sift-pilot-local/runtime-image-identity.json').read_text()); approved_child=image_identity['main_amd64_manifest_digest']; approved_repository=D['image']['repository']; approved_index=image_identity['main_index_digest']
if runtime_positive:
 for image_case,image_value in (('bare_repository_index',approved_repository+'@'+approved_index),('bare_repository_amd64_child',approved_repository+'@'+approved_child),('unknown_runtime_prefix','unknown-runtime://'+approved_repository+'@'+approved_index)):
  image_root=runroot/'image-representations'/image_case;shutil.copytree(seed_root,image_root);image_rec=image_root/'receipts';image_art=image_root/'artifacts';image_private=image_root/'private';image_state=runroot/'image-representation-state'/image_case;image_state.mkdir(parents=True,mode=0o700);(image_state/'files').mkdir(mode=0o700)
  image_map=image_private/'private-input-map.json';image_map_data=json.loads(image_map.read_text());image_map_data['trial-credentials']['data_dir']=str(image_private/'data');image_map.write_text(json.dumps(image_map_data,sort_keys=True,separators=(',',':'))+'\n');image_map.chmod(0o600)
  image_allowed=[]
  for image_argv,image_response in allowed:
   image_argv=list(image_argv)
   if image_argv[0]=='openssl':image_argv[-1]=str(image_private/'data'/'leaf')
   image_allowed.append({'argv':image_argv,'response':str(image_root/'observations'/image_response)})
  image_config=image_state/'allowed.json';image_config.write_text(json.dumps(image_allowed,separators=(',',':')));image_log=image_state/'calls.jsonl';image_env=env.copy();image_env.update({'RUN_FAKE_LOG':str(image_log),'RUN_FAKE_ALLOWED':str(image_config),'RUN_FAKE_STATE':str(image_state),'RUN_FAKE_RECEIPT':str(image_rec),'SIFT_PILOT_PRIVATE_ROOT':str(image_private),'RUN_FAKE_SERVER_IMAGE_ID':image_value})
  image_command=[str(entry_path),'run','--descriptor',str(image_root/'descriptor.json'),'--receipt-dir',str(image_rec),'--artifact-dir',str(image_art)];image_deadline=image_rec/'pilot-deadline.json';image_cost_path=image_rec/'controller-cost-inputs.json';image_observation=image_rec/'cost-observation.json';image_clock_diag={'pre_first_ns':time.monotonic_ns()}
  for stale in (image_deadline,image_observation):
   if stale.exists():stale.unlink()
  image_cost=json.loads(image_cost_path.read_text());image_cost.pop('observation_binding',None);image_cost_path.write_text(json.dumps(image_cost,sort_keys=True,separators=(',',':'))+'\n');image_cost_path.chmod(0o600)
  image_first=subprocess.run(image_command,capture_output=True,text=True,env=image_env);image_clock_diag['post_first_ns']=time.monotonic_ns();image_first_calls=[json.loads(x) for x in image_log.read_text().splitlines()] if image_log.exists() else [];image_first_receipt=json.loads(image_observation.read_text()) if image_observation.is_file() else None;image_clock_diag['first_exit']=image_first.returncode;image_clock_diag['first_stderr']=image_first.stderr;image_clock_diag['first_call_count']=len(image_first_calls);image_clock_diag['first_deadline']=json.loads(image_deadline.read_text()) if image_deadline.is_file() else None;image_clock_diag['first_receipt_binding']=image_first_receipt.get('controller_binding') if image_first_receipt else None
  if image_first.returncode==1 and 'cost observation ready for controller review' in image_first.stderr and image_first_receipt and all(x['returncode']!=97 for x in image_first_calls):
   image_cost=json.loads(image_cost_path.read_text());image_cost['observation_binding']=image_first_receipt['controller_binding'];image_cost_path.write_text(json.dumps(image_cost,sort_keys=True,separators=(',',':'))+'\n');image_cost_path.chmod(0o600);image_log.write_text('');image_clock_diag['pre_retry_ns']=time.monotonic_ns();image_proc=subprocess.run(image_command,capture_output=True,text=True,env=image_env);image_clock_diag['post_retry_ns']=time.monotonic_ns();image_clock_diag['retry_deadline']=json.loads(image_deadline.read_text()) if image_deadline.is_file() else None
  else:image_proc=image_first
  image_calls=[json.loads(x) for x in image_log.read_text().splitlines()] if image_log.exists() else [];image_pods=[json.loads(x) for x in (image_state/'pod-snapshots.jsonl').read_text().splitlines()] if (image_state/'pod-snapshots.jsonl').exists() else [];image_index_path=image_art/'artifact-index.json';image_index_raw=image_index_path.read_bytes() if image_index_path.is_file() else b'';image_index=json.loads(image_index_raw) if image_index_raw else None;image_receipt=json.loads((image_rec/'pilot-run-receipt.json').read_text()) if (image_rec/'pilot-run-receipt.json').is_file() else None
  image_spec_ok=bool(image_pods and all(next(x['image'] for x in p['spec']['containers'] if x['name']=='server')==approved_repository+'@'+approved_index for p in image_pods));image_id_ok=bool(image_pods and all(next(x['imageID'] for x in p['status']['containerStatuses'] if x['name']=='server')==image_value for p in image_pods));image_runner_calls=[x for x in image_calls if x['argv'][:2]==['kubectl','exec'] and 'run.py' in x['argv']];image_helper_calls=[x for x in image_calls if x['argv'][:2]==['kubectl','exec'] and 'server-control.py' in x['argv']];expected_image_positive=image_case!='unknown_runtime_prefix';image_passed=bool(image_proc.returncode==0 and image_spec_ok and image_id_ok and image_index is not None and image_index['files']==[outer_artifact] and image_receipt is not None and image_receipt['artifact_count']==1 and image_receipt['artifact_index_sha256']==sha(image_index_raw) and all(x['returncode']!=97 for x in image_calls)) if expected_image_positive else bool(image_proc.returncode!=0 and image_spec_ok and image_id_ok and len(image_pods)==1 and not image_runner_calls and not image_helper_calls and all(x['returncode']!=97 for x in image_calls))
  runtime_image_positive_results.append({'name':image_case,'image_id':image_value,'expected':'accept' if expected_image_positive else 'reject at runtime image prefix guard','actual_exit':image_proc.returncode,'stderr':image_proc.stderr,'clock_diagnostic':image_clock_diag,'pod_reads':len(image_pods),'spec_kept_index':image_spec_ok,'observed_identity_matches_fixture':image_id_ok,'host_index_one_row':bool(image_index and image_index.get('files')==[outer_artifact]),'receipt_raw_index_sha256_matches':bool(image_receipt and image_receipt.get('artifact_index_sha256')==sha(image_index_raw)),'runner_calls':len(image_runner_calls),'helper_calls':len(image_helper_calls),'case_passed':image_passed,'provider_calls':len(image_calls),'provider_prefix':[{'argv':x['argv'],'exit':x['returncode'],'stderr':x['stderr']} for x in image_calls[:min(12,len(image_calls))]],'unlisted_argv_count':sum(x['returncode']==97 for x in image_calls)})
negative_mutation_fixtures=[{'name':'replayed_request_id_changed_payload','mutation':{'same_request_id':'pause-1','action':'resume_restart'},'expected':'source restart request changed under a seen ID'},{'name':'wrong_pod_uid','mutation':{'pod_uid':'synthetic-wrong-pod-uid'},'expected':'restart helper result binding mismatch'},{'name':'wrong_restart_count','mutation':{'observed_container_restart_count':2,'expected_before_resume':0},'expected':'paused server did not retain its process and count'},{'name':'wrong_restart_order','mutation':{'restart_index':2,'before':'resume-1'},'expected':'restart helper result binding mismatch'},{'name':'authority_binding_mismatch','mutation':{'source_commit':'0'*40},'expected':'authority binding mismatch'},{'name':'authority_expired','mutation':{'expires_at_utc':'2000-01-01T00:00:00Z'},'expected':'authority expired or not yet valid'},{'name':'authority_future_issued','mutation':{'issued_at_utc':'2099-01-01T00:00:00Z'},'expected':'authority expired or not yet valid'},{'name':'changed_deadline','mutation':{'deadline_monotonic_ns':1},'expected':'run deadline receipt invalid'},{'name':'backward_clock','mutation':{'clock_ns_sequence':[2000,1999]},'expected':'run deadline receipt invalid'},{'name':'node_uid_mismatch','mutation':{'node_uid':'synthetic-wrong-node-uid'},'expected':'approved node readiness or capacity mismatch'},{'name':'node_not_ready','mutation':{'ready':'False'},'expected':'approved node readiness or capacity mismatch'},{'name':'node_pressure','mutation':{'DiskPressure':'True'},'expected':'approved node readiness or capacity mismatch'},{'name':'insufficient_headroom','mutation':{'assigned_pods':1,'requests_exceed_allocatable':True},'expected':'node headroom insufficient'},{'name':'registry_digest_mismatch','mutation':{'image_summary_digest':'sha256:'+'0'*64},'expected':'registry image identity mismatch'},{'name':'runtime_image_wrong_digest','mutation':{'image_id':'wrong-digest'},'expected':'pilot server runtime image digest mismatch'},{'name':'runtime_image_wrong_repository','mutation':{'image_id':'wrong-repository'},'expected':'pilot server runtime image repository mismatch'},{'name':'registry_wrong_tag','mutation':{'tag':'wrong-tag'},'expected':'registry tag mapping mismatch'},{'name':'registry_wrong_image','mutation':{'image':'wrong.invalid/other/image'},'expected':'registry tag mapping mismatch'}]
runtime_mutation_results=[]
if runtime_positive and all(x['case_passed'] for x in runtime_image_positive_results):
 expected_diagnostics={'replayed_request_id_changed_payload':'source restart request changed under a seen ID','wrong_pod_uid':'restart helper result binding mismatch','wrong_restart_count':'pilot Pod restart count mismatch','wrong_restart_order':'restart helper result binding mismatch','authority_binding_mismatch':'authority binding mismatch','authority_expired':'authority expired or not yet valid','authority_future_issued':'authority expired or not yet valid','changed_deadline':'run deadline receipt invalid','backward_clock':'run deadline receipt invalid','node_uid_mismatch':'approved node readiness or capacity mismatch','node_not_ready':'approved node readiness or capacity mismatch','node_pressure':'approved node readiness or capacity mismatch','insufficient_headroom':'node headroom insufficient','registry_digest_mismatch':'registry image identity mismatch','runtime_image_wrong_digest':'pilot server runtime image digest mismatch','runtime_image_wrong_repository':'pilot server runtime image repository mismatch','registry_wrong_tag':'registry tag mapping mismatch','registry_wrong_image':'registry tag mapping mismatch'}
 for mutation_case in negative_mutation_fixtures:
  name=mutation_case['name']
  if name=='backward_clock':
   seam_path=pathlib.Path('/private/tmp/aw-sift-pilot-local/runtime-clock-seam.json')
   seam=json.loads(seam_path.read_text()) if seam_path.is_file() else {}
   backward=seam.get('backward',{})
   runtime_mutation_results.append({'name':name,'executed':True,'stage':'internal admit_run composition, not CLI','actual_exit':backward.get('actual_exit'),'expected_diagnostic':'ContractError: monotonic clock moved backward','actual_diagnostic':backward.get('error'),'safe_reads':backward.get('safe_reads'),'provider_writes':backward.get('provider_writes'),'exact_safe_argv_prefix':backward.get('argv_prefix',[]),'same_function_forward_positive':seam.get('positive',{}),'case_passed':bool(backward.get('case_passed'))})
   continue
  case_root=runroot/'mutations'/name;case_root.parent.mkdir(mode=0o700,exist_ok=True);shutil.copytree(seed_root,case_root);case_rec=case_root/'receipts';case_art=case_root/'artifacts';case_private=case_root/'private';case_obs=case_root/'observations';case_state=runroot/'mutation-state'/name;case_state.mkdir(parents=True,mode=0o700);(case_state/'files').mkdir(mode=0o700)
  map_path=case_private/'private-input-map.json';map_data=json.loads(map_path.read_text());map_data['trial-credentials']['data_dir']=str(case_private/'data');map_path.write_text(json.dumps(map_data,sort_keys=True,separators=(',',':'))+'\n');map_path.chmod(0o600)
  if name in ('authority_binding_mismatch','authority_expired','authority_future_issued'):
   auth_path=case_rec/'controller-runtime-authorization.json';auth=json.loads(auth_path.read_text())
   if name=='authority_binding_mismatch':auth['source_commit']='0'*40
   elif name=='authority_expired':auth['expires_at_utc']='2000-01-01T00:00:00Z'
   else:auth['issued_at_utc']='2099-01-01T00:00:00Z'
   auth_bytes=(json.dumps(auth,sort_keys=True,separators=(',',':'))+'\n').encode();auth_path.write_bytes(auth_bytes);auth_path.chmod(0o600);cost_path=case_rec/'controller-cost-inputs.json';cost=json.loads(cost_path.read_text());cost['authorization_sha256']=hashlib.sha256(auth_bytes).hexdigest();cost_path.write_text(json.dumps(cost,sort_keys=True,separators=(',',':'))+'\n');cost_path.chmod(0o600)
  if name in ('node_uid_mismatch','node_not_ready','node_pressure'):
   node_path=case_obs/'response-00.json';node_data=json.loads(node_path.read_text());node_obj=node_data['items'][0]
   if name=='node_uid_mismatch':node_obj['metadata']['uid']='synthetic-wrong-node-uid'
   elif name=='node_not_ready':next(x for x in node_obj['status']['conditions'] if x['type']=='Ready')['status']='False'
   else:next(x for x in node_obj['status']['conditions'] if x['type']=='DiskPressure')['status']='True'
   node_path.write_text(json.dumps(node_data,sort_keys=True,separators=(',',':'))+'\n')
  if name=='insufficient_headroom':
   pods_path=case_obs/'response-01.json';pods_data=json.loads(pods_path.read_text());pods_data['items']=[{'spec':{'nodeName':'qa-node','containers':[{'resources':{'requests':{'cpu':'2','memory':'4Gi','ephemeral-storage':'20Gi'}}}]}}];pods_path.write_text(json.dumps(pods_data,sort_keys=True,separators=(',',':'))+'\n')
  if name=='registry_digest_mismatch':
   image_path=case_obs/'response-06.json';image_data=json.loads(image_path.read_text());image_data['image_summary']['digest']='sha256:'+'0'*64;image_path.write_text(json.dumps(image_data,sort_keys=True,separators=(',',':'))+'\n')
  if name in ('registry_wrong_tag','registry_wrong_image'):
   tags_path=case_obs/'response-07.json';tags_data=json.loads(tags_path.read_text())
   if name=='registry_wrong_tag':tags_data[0]['tag']=tags_data[0]['tag'].rsplit('/',1)[0]+'/wrong-tag'
   else:tags_data[0]['image']='wrong.invalid/other/image'
   tags_path.write_text(json.dumps(tags_data,sort_keys=True,separators=(',',':'))+'\n')
  case_allowed=[]
  for argv,response in allowed:
   actual_argv=list(argv)
   if actual_argv[0]=='openssl':actual_argv[-1]=str(case_private/'data'/'leaf')
   case_allowed.append({'argv':actual_argv,'response':str(case_obs/response)})
  case_config=case_state/'allowed.json';case_config.write_text(json.dumps(case_allowed,separators=(',',':')));case_log=case_state/'calls.jsonl';case_env=env.copy();case_runtime_image_value='containerd://'+approved_repository+'@'+approved_index
  if name=='runtime_image_wrong_digest':case_runtime_image_value='containerd://'+approved_repository+'@sha256:'+'0'*64
  if name=='runtime_image_wrong_repository':case_runtime_image_value='containerd://wrong.invalid/other/image@'+approved_index
  case_env.update({'RUN_FAKE_LOG':str(case_log),'RUN_FAKE_ALLOWED':str(case_config),'RUN_FAKE_STATE':str(case_state),'RUN_FAKE_RECEIPT':str(case_rec),'SIFT_PILOT_PRIVATE_ROOT':str(case_private),'RUN_FAKE_MUTATION':name,'RUN_FAKE_SERVER_IMAGE_ID':case_runtime_image_value})
  case_deadline=case_rec/'pilot-deadline.json';case_observation=case_rec/'cost-observation.json';case_cost_path=case_rec/'controller-cost-inputs.json'
  for stale in (case_deadline,case_observation):
   if stale.exists():stale.unlink()
  case_cost_value=json.loads(case_cost_path.read_text());case_cost_value.pop('observation_binding',None);case_cost_path.write_text(json.dumps(case_cost_value,sort_keys=True,separators=(',',':'))+'\n');case_cost_path.chmod(0o600)
  case_command=[str(entry_path),'run','--descriptor',str(case_root/'descriptor.json'),'--receipt-dir',str(case_rec),'--artifact-dir',str(case_art)];case_prepare_env=case_env.copy();case_prepare_env.pop('RUN_FAKE_MUTATION',None);case_first=subprocess.run(case_command,capture_output=True,text=True,env=case_prepare_env);case_first_calls=[json.loads(x) for x in case_log.read_text().splitlines()] if case_log.exists() else [];case_first_observation=json.loads(case_observation.read_text()) if case_observation.is_file() else None
  if case_first.returncode==1 and 'cost observation ready for controller review' in case_first.stderr and case_first_observation and all(x['returncode']!=97 for x in case_first_calls):
   case_cost_value=json.loads(case_cost_path.read_text());case_cost_value['observation_binding']=case_first_observation['controller_binding'];case_cost_path.write_text(json.dumps(case_cost_value,sort_keys=True,separators=(',',':'))+'\n');case_cost_path.chmod(0o600);case_log.write_text('')
   if name=='changed_deadline':
    deadline_value=json.loads(case_deadline.read_text());deadline_value['deadline_monotonic_ns']+=1;case_deadline.write_text(json.dumps(deadline_value,sort_keys=True,separators=(',',':'))+'\n');case_deadline.chmod(0o600);(case_state/'deadline-mutated').write_text('fixture changed exactly one deadline nanosecond after the valid first observation\n');case_env.pop('RUN_FAKE_MUTATION',None)
   case_proc=subprocess.run(case_command,capture_output=True,text=True,env=case_env)
  else:case_proc=case_first
  case_calls=[json.loads(x) for x in case_log.read_text().splitlines()] if case_log.exists() else [];case_creates=[json.loads(x) for x in (case_state/'creates.jsonl').read_text().splitlines()] if (case_state/'creates.jsonl').exists() else [];case_callbacks=[x for x in case_calls if len(x['argv'])>3 and x['argv'][0:2]==['kubectl','exec'] and x['argv'][x['argv'].index('--')+1:x['argv'].index('--')+3]==['python3','/opt/sift-pilot/server-control.py']];case_runner=[x for x in case_calls if len(x['argv'])>3 and x['argv'][0:2]==['kubectl','exec'] and x['argv'][x['argv'].index('--')+1:x['argv'].index('--')+3]==['python3','/opt/sift-pilot/run.py']];case_acks=[x for x in case_calls if x['argv'][0:3]==['kubectl','exec','-i'] and x['argv'][-1]=='/work/control/ack.json'];case_transitions=[json.loads(x) for x in (case_state/'transitions.jsonl').read_text().splitlines()] if (case_state/'transitions.jsonl').exists() else [];case_pods=[json.loads(x) for x in (case_state/'pod-snapshots.jsonl').read_text().splitlines()] if (case_state/'pod-snapshots.jsonl').exists() else [];case_runner_events=[json.loads(x) for x in (case_state/'source-runner-events.jsonl').read_text().splitlines()] if (case_state/'source-runner-events.jsonl').exists() else [];case_requests=[x for x in case_runner_events if x.get('event')=='source_request_written'];outer_error='supervised pilot run failed' in (case_proc.stdout+'\n'+case_proc.stderr).lower();diag_ok=(outer_error and len(case_transitions)==1 and len(case_requests)>=2 and case_requests[0]['request_id']==case_requests[1]['request_id'] and case_requests[0]['action']=='pause' and case_requests[1]['action']=='resume_restart') if name=='replayed_request_id_changed_payload' else (outer_error and len(case_transitions)==1 and case_transitions[0]['control_result']['pod_uid']!=case_transitions[0]['request']['pod_uid']) if name=='wrong_pod_uid' else (outer_error and len(case_transitions)==1 and case_transitions[0]['control_result']['restart_index']!=case_transitions[0]['request']['restart_index']) if name=='wrong_restart_order' else (outer_error and len(case_transitions)==1 and case_transitions[0]['request']['action']=='pause' and len(case_acks)==0 and len(case_callbacks)==1 and len(case_pods)>=2 and case_pods[-1]['status']['containerStatuses'][0]['restartCount']==1 and (case_state/'count-mutated').exists()) if name=='wrong_restart_count' else (outer_error and len(case_pods)==1 and next(x['imageID'] for x in case_pods[0]['status']['containerStatuses'] if x['name']=='server')==case_runtime_image_value and not case_callbacks and not case_runner) if name in ('runtime_image_wrong_digest','runtime_image_wrong_repository') else expected_diagnostics[name].lower() in (case_proc.stdout+'\n'+case_proc.stderr).lower();prefix_ok=(name=='replayed_request_id_changed_payload' and len(case_callbacks)==1 and len(case_acks)==1) or (name in ('wrong_pod_uid','wrong_restart_order') and len(case_callbacks)==1 and len(case_acks)==0) or (name=='wrong_restart_count' and len(case_callbacks)==1 and len(case_acks)==0) or (name in ('changed_deadline','backward_clock') and len(case_creates)==0 and not case_runner) or (name in ('runtime_image_wrong_digest','runtime_image_wrong_repository') and len(case_pods)==1 and not case_runner and not case_callbacks) or (name not in ('replayed_request_id_changed_payload','wrong_pod_uid','wrong_restart_count','wrong_restart_order','changed_deadline','backward_clock','runtime_image_wrong_digest','runtime_image_wrong_repository') and len(case_creates)==0 and not case_runner);deadline_mutation_record=None
  if name=='changed_deadline':
   deadline_mutation_record=json.loads((case_rec/'pilot-deadline.json').read_text()) if (case_rec/'pilot-deadline.json').is_file() else None
   diag_ok=bool(case_proc.returncode!=0 and expected_diagnostics[name] in case_proc.stderr and (case_state/'deadline-mutated').is_file() and deadline_mutation_record and deadline_mutation_record['deadline_monotonic_ns']-deadline_mutation_record['started_monotonic_ns']==5400000000001 and len(case_calls)==0 and not case_creates and not case_runner)
  case_passed=case_proc.returncode!=0 and diag_ok and prefix_ok and all(x['returncode']!=97 for x in case_calls)
  runtime_mutation_results.append({'name':name,'executed':True,'actual_exit':case_proc.returncode,'stdout':case_proc.stdout,'stderr':case_proc.stderr,'expected_diagnostic':expected_diagnostics[name],'diagnostic_match':diag_ok,'deadline_mutation_record':deadline_mutation_record,'guard_evidence':'contract.py:_run_phase checks the persisted deadline schema, bindings, exact 5400-second delta, and expiry before namespace operations' if name=='changed_deadline' else None,'call_count':len(case_calls),'provider_exit_97_count':sum(x['returncode']==97 for x in case_calls),'create_kinds':[x['kind'] for x in case_creates],'runner_calls':len(case_runner),'restart_helper_calls':len(case_callbacks),'ack_writes':len(case_acks),'case_passed':case_passed,'calls':case_calls})
  if not case_passed:break

# After the faithful main run, exercise the current production admission seam
# with enabled synthetic telemetry replies. Every named read is accepted.
cost_root=runroot/'cost-observation-probe';shutil.copytree(seed_root,cost_root)
cost_rec=cost_root/'receipts';cost_art=cost_root/'artifacts';cost_private=cost_root/'private';cost_obs=cost_root/'observations'
for stale in (cost_rec/'pilot-deadline.json',cost_rec/'cost-observation.json'):
 if stale.exists() or stale.is_symlink(): stale.unlink()
cost_input_path=cost_rec/'controller-cost-inputs.json';cost_input_value=json.loads(cost_input_path.read_text());cost_input_value.pop('observation_binding',None);cost_input_path.write_text(json.dumps(cost_input_value,sort_keys=True,separators=(',',':'))+'\n');cost_input_path.chmod(0o600)
cost_map_path=cost_private/'private-input-map.json';cost_map=json.loads(cost_map_path.read_text());cost_map['trial-credentials']['data_dir']=str(cost_private/'data');cost_map_path.write_text(json.dumps(cost_map,sort_keys=True,separators=(',',':'))+'\n');cost_map_path.chmod(0o600)
cost_observation_argvs=[('gcloud','logging','sinks','list','--project=axiom-502607','--format=json'),('gcloud','logging','metrics','list','--project=axiom-502607','--format=json'),('gcloud','logging','buckets','list','--location=global','--project=axiom-502607','--format=json'),('kubectl','get','operatorconfig','-n','gmp-public','config','-o','json'),('kubectl','get','podmonitorings.monitoring.googleapis.com','--all-namespaces','-o','json'),('kubectl','get','clusterpodmonitorings.monitoring.googleapis.com','-o','json'),('kubectl','get','clusternodemonitorings.monitoring.googleapis.com','-o','json'),('kubectl','get','opentelemetrycollectors.opentelemetry.io','--all-namespaces','-o','json'),('kubectl','get','instrumentation.opentelemetry.io','--all-namespaces','-o','json'),('kubectl','get','mutatingwebhookconfigurations','-o','json')]
cost_observation_values=[[{'name':'_Default','destination':'logging.googleapis.com/projects/axiom-502607/locations/global/buckets/_Default','disabled':False}],[{'name':'_DefaultMetric'}],[{'name':'projects/axiom-502607/locations/global/buckets/_Required','retentionDays':400},{'name':'projects/axiom-502607/locations/global/buckets/_Default','retentionDays':30}],{'apiVersion':'monitoring.googleapis.com/v1','kind':'OperatorConfig','metadata':{'name':'config','namespace':'gmp-public'},'spec':{'collection':{'filter':{'matchOneOf':[]}}}},{'items':[]},{'items':[]},{'items':[]},{'items':[]},{'items':[]},{'items':[]}]
cost_responses={}
for argv,response_name in allowed:
 actual=list(argv)
 if actual[0]=='openssl':actual[-1]=str(cost_private/'data'/'leaf')
 cost_responses[tuple(actual)]=(cost_obs/response_name).read_bytes()
for argv,value in zip(cost_observation_argvs,cost_observation_values):cost_responses[argv]=(json.dumps(value,sort_keys=True,separators=(',',':'))+'\n').encode()
class CostObservationProvider:
 def __init__(self,responses):self.responses=responses;self.calls=[];self.deadlines=[];self.write_attempts=0;self.fixture_error=None
 def call(self,argv,*,deadline_monotonic_ns):
  argv=tuple(argv);self.calls.append(argv);self.deadlines.append(deadline_monotonic_ns)
  if argv not in self.responses:self.fixture_error='unlisted provider argv';raise AssertionError('unlisted provider argv')
  return SimpleNamespace(returncode=0,stdout=self.responses[argv],stderr=b'')
cost_provider=CostObservationProvider(cost_responses)
cost_args=argparse.Namespace(phase='run',descriptor=str(cost_root/'descriptor.json'),receipt_dir=str(cost_rec),artifact_dir=str(cost_art),private_root=str(cost_private))
cost_contract_spec=importlib.util.spec_from_file_location('sift_pilot_cost_observation_probe',entry_path.with_name('sift-pilot-contract.py'));cost_contract=importlib.util.module_from_spec(cost_contract_spec);cost_contract_spec.loader.exec_module(cost_contract)
cost_context=None;cost_actual_exit=0;cost_error=None
try:cost_context=cost_contract.admit_run(cost_args,provider=cost_provider,clock_ns=lambda:1_000_000_000)
except Exception as exc:cost_actual_exit=1;cost_error=type(exc).__name__+': '+str(exc)
cost_first_calls=list(cost_provider.calls);cost_first_receipt=json.loads((cost_rec/'cost-observation.json').read_text()) if (cost_rec/'cost-observation.json').is_file() else None;cost_deadline_before=json.loads((cost_rec/'pilot-deadline.json').read_text()) if (cost_rec/'pilot-deadline.json').is_file() else None
cost_first_passed=bool(cost_actual_exit==1 and cost_error=='ContractError: cost observation ready for controller review' and cost_first_receipt and stat.S_IMODE((cost_rec/'cost-observation.json').stat().st_mode)==0o600 and len(cost_first_calls)==19 and cost_provider.write_attempts==0 and cost_provider.fixture_error is None and cost_first_receipt.get('status')=='ready' and cost_first_receipt.get('forecast',{}).get('total_cents',1001)<=1000 and cost_first_receipt.get('forecast',{}).get('assumptions',{}).get('log_bytes',0)==134217728 and cost_first_receipt.get('forecast',{}).get('assumptions',{}).get('metric_bytes',0)==4194304 and cost_first_receipt.get('forecast',{}).get('assumptions',{}).get('prometheus_samples',0)==2000000 and cost_first_receipt.get('forecast',{}).get('assumptions',{}).get('trace_spans',0)==1000000 and cost_first_receipt.get('forecast',{}).get('contingency_cents')==500)
if cost_first_passed:
 cost_input_value=json.loads(cost_input_path.read_text());cost_input_value['observation_binding']=cost_first_receipt['controller_binding'];cost_input_path.write_text(json.dumps(cost_input_value,sort_keys=True,separators=(',',':'))+'\n');cost_input_path.chmod(0o600);cost_provider.calls=[];cost_provider.deadlines=[]
 try:cost_context=cost_contract.admit_run(cost_args,provider=cost_provider,clock_ns=lambda:1_000_000_000);cost_actual_exit=0;cost_error=None
 except Exception as exc:cost_actual_exit=1;cost_error=type(exc).__name__+': '+str(exc)
cost_second_calls=list(cost_provider.calls);cost_deadline_after=json.loads((cost_rec/'pilot-deadline.json').read_text()) if (cost_rec/'pilot-deadline.json').is_file() else None
cost_retry_passed=bool(cost_actual_exit==0 and cost_context is not None and getattr(cost_context,'cost_cents',1001)<=1000 and len(cost_second_calls)==19 and cost_provider.write_attempts==0 and cost_provider.fixture_error is None and cost_deadline_before==cost_deadline_after and all(x==cost_deadline_before['deadline_monotonic_ns'] for x in cost_provider.deadlines)) if cost_first_passed else False
cost_receipt_path=cost_rec/'cost-observation.json';cost_receipt_exists=cost_receipt_path.is_file();cost_input=json.loads((cost_rec/'controller-cost-inputs.json').read_text());cost_cluster=json.loads((cost_obs/'response-02.json').read_text());cost_log_components=cost_cluster.get('loggingConfig',{}).get('componentConfig',{}).get('enableComponents',[]);cost_gmp=cost_cluster.get('monitoringConfig',{}).get('managedPrometheusConfig',{}).get('enabled') is True
cost_expected_assumptions={'log_bytes':134217728,'metric_bytes':4194304,'prometheus_samples':2000000,'trace_spans':1000000,'contingency_usd':'5.00','basis':'forecast_assumption'}
cost_old_evidence_basis={k:v.get('basis') for k,v in cost_input.get('ceiling_evidence',{}).items()}
cost_matrix_results=[]
def run_cost_case(case_name, mutation):
 case_root=runroot/'cost-controls'/case_name;case_root.parent.mkdir(parents=True,exist_ok=True);shutil.copytree(cost_root,case_root);case_rec=case_root/'receipts';case_private=case_root/'private';case_obs=case_root/'observations'
 for stale in (case_rec/'pilot-deadline.json',case_rec/'cost-observation.json'):
  if stale.exists() or stale.is_symlink(): stale.unlink()
 case_cost_path=case_rec/'controller-cost-inputs.json';case_cost=json.loads(case_cost_path.read_text());case_cost.pop('observation_binding',None);case_cost_path.write_text(json.dumps(case_cost,sort_keys=True,separators=(',',':'))+'\n');case_cost_path.chmod(0o600)
 case_map_path=case_private/'private-input-map.json';case_map=json.loads(case_map_path.read_text());case_map['trial-credentials']['data_dir']=str(case_private/'data');case_map_path.write_text(json.dumps(case_map,sort_keys=True,separators=(',',':'))+'\n');case_map_path.chmod(0o600)
 responses=dict(cost_responses);old_tls=next(k for k in responses if k and k[0]=='openssl');tls_value=responses.pop(old_tls);new_tls=tuple(str(case_private/'data'/'leaf') if x==old_tls[-1] else x for x in old_tls);responses[new_tls]=tls_value
 provider=CostObservationProvider(responses);case_args=argparse.Namespace(phase='run',descriptor=str(case_root/'descriptor.json'),receipt_dir=str(case_rec),artifact_dir=str(case_root/'artifacts'),private_root=str(case_private));clock=lambda:1_000_000_000
 kind, value=mutation; target_argv=cost_observation_argvs[0]
 if kind in ('malformed','duplicate','nonfinite','wrong_shape'): provider.responses[target_argv]=value
 if kind=='unsupported_destination': provider.responses[target_argv]=json.dumps([{'name':'extra','destination':'bigquery.googleapis.com/projects/other/datasets/private','disabled':False}],separators=(',',':')).encode()
 if kind=='missing_signal':
  cluster_argv=next(k for k in provider.responses if k[:3]==('gcloud','container','clusters'))
  cluster=json.loads(provider.responses[cluster_argv]);cluster['loggingConfig']['componentConfig']['enableComponents']=['SYSTEM_COMPONENTS'];provider.responses[cluster_argv]=json.dumps(cluster,sort_keys=True,separators=(',',':')).encode()
 if kind=='disabled_gmp':
  provider.responses[cost_observation_argvs[3]]=json.dumps({'apiVersion':'monitoring.googleapis.com/v1','kind':'OperatorConfig','metadata':{'name':'config','namespace':'gmp-public'},'spec':{'collection':{'filter':{'matchOneOf':[]}}}},separators=(',',':')).encode()
  cluster_argv=next(k for k in provider.responses if k[:3]==('gcloud','container','clusters'))
  cluster=json.loads(provider.responses[cluster_argv]);cluster['monitoringConfig']['managedPrometheusConfig']['enabled']=False;provider.responses[cluster_argv]=json.dumps(cluster,sort_keys=True,separators=(',',':')).encode()
 if kind=='over_budget':
  case_cost['rates_usd']['node_hour']='100';case_cost_path.write_text(json.dumps(case_cost,sort_keys=True,separators=(',',':'))+'\n');case_cost_path.chmod(0o600)
 first_error=None;first_exit=0;first_context=None
 try:first_context=cost_contract.admit_run(case_args,provider=provider,clock_ns=clock)
 except Exception as exc:first_exit=1;first_error=type(exc).__name__+': '+str(exc)
 first_calls=list(provider.calls);receipt_path=case_rec/'cost-observation.json';receipt=json.loads(receipt_path.read_text()) if receipt_path.is_file() else None
 expected={'malformed':'cost target observation JSON invalid: logging_sinks','duplicate':'duplicate JSON key','nonfinite':'non-finite provider JSON','wrong_shape':'cost target observation array invalid: logging_sinks','unsupported_destination':'ContractError: cost observation unsupported: unsupported_logging_destination','missing_signal':'ContractError: cost observation unsupported: logging_components_unsupported','disabled_gmp':'ContractError: cost observation unsupported: managed_prometheus_disabled','over_budget':'ContractError: cost observation unsupported: forecast_exceeds_cost_cap'}
 if kind=='over_budget':
  passed=bool(first_exit==1 and first_error==expected[kind] and receipt and receipt.get('status')=='unsupported' and receipt.get('unsupported_code')=='forecast_exceeds_cost_cap' and receipt.get('forecast',{}).get('contingency_cents')==500 and receipt.get('forecast',{}).get('total_cents',0)>1000 and len(first_calls)==19 and provider.write_attempts==0)
 elif kind in ('malformed','duplicate','nonfinite','wrong_shape'):
  passed=bool(first_exit==1 and first_error and expected[kind] in first_error and len(first_calls)==10 and provider.write_attempts==0 and receipt is None)
 elif kind in ('unsupported_destination','missing_signal','disabled_gmp'):
  passed=bool(first_exit==1 and first_error==expected[kind] and receipt and receipt.get('status')=='unsupported' and len(first_calls)==19 and provider.write_attempts==0)
 else: passed=False
 results={'name':case_name,'kind':kind,'exit':first_exit,'diagnostic':first_error,'read_count':len(first_calls),'receipt_status':receipt.get('status') if receipt else None,'forecast_total_cents':receipt.get('forecast',{}).get('total_cents') if receipt else None,'contingency_cents':receipt.get('forecast',{}).get('contingency_cents') if receipt else None,'provider_writes':provider.write_attempts,'case_passed':passed}
 cost_matrix_results.append(results)
for case_name,mutation in [('malformed_json',('malformed',b'{')),('duplicate_json_key',('duplicate',b'[ {"name":"a","name":"b"} ]')),('nonfinite_json',('nonfinite',b'[ {"amount":NaN} ]')),('wrong_shape_json',('wrong_shape',b'{"sinks":[]}')),('unsupported_destination',('unsupported_destination',None)),('missing_enabled_signal',('missing_signal',None)),('disabled_managed_prometheus',('disabled_gmp',None)),('forecast_over_cap_with_reserve',('over_budget',None))]:
 run_cost_case(case_name,mutation)
def run_bound_cost_case(case_name, mutation):
 case_root=runroot/'cost-controls'/case_name;case_root.parent.mkdir(parents=True,exist_ok=True);shutil.copytree(cost_root,case_root);case_rec=case_root/'receipts';case_private=case_root/'private';case_obs=case_root/'observations'
 for stale in (case_rec/'pilot-deadline.json',case_rec/'cost-observation.json'):
  if stale.exists() or stale.is_symlink(): stale.unlink()
 case_cost_path=case_rec/'controller-cost-inputs.json';case_cost=json.loads(case_cost_path.read_text());case_cost.pop('observation_binding',None);case_cost_path.write_text(json.dumps(case_cost,sort_keys=True,separators=(',',':'))+'\n');case_cost_path.chmod(0o600)
 case_map_path=case_private/'private-input-map.json';case_map=json.loads(case_map_path.read_text());case_map['trial-credentials']['data_dir']=str(case_private/'data');case_map_path.write_text(json.dumps(case_map,sort_keys=True,separators=(',',':'))+'\n');case_map_path.chmod(0o600)
 responses=dict(cost_responses);old_tls=next(k for k in responses if k and k[0]=='openssl');tls_value=responses.pop(old_tls);new_tls=tuple(str(case_private/'data'/'leaf') if x==old_tls[-1] else x for x in old_tls);responses[new_tls]=tls_value
 provider=CostObservationProvider(responses);case_args=argparse.Namespace(phase='run',descriptor=str(case_root/'descriptor.json'),receipt_dir=str(case_rec),artifact_dir=str(case_root/'artifacts'),private_root=str(case_private));clock=lambda:1_000_000_000
 try:cost_contract.admit_run(case_args,provider=provider,clock_ns=clock);first_error=None
 except Exception as exc:first_error=type(exc).__name__+': '+str(exc)
 receipt_path=case_rec/'cost-observation.json';receipt=json.loads(receipt_path.read_text()) if receipt_path.is_file() else None;first_calls=list(provider.calls);first_ok=bool(first_error=='ContractError: cost observation ready for controller review' and receipt and receipt.get('status')=='ready' and len(first_calls)==19 and provider.write_attempts==0)
 if first_ok:
  case_cost=json.loads(case_cost_path.read_text());case_cost['observation_binding']=receipt['controller_binding'];case_cost_path.write_text(json.dumps(case_cost,sort_keys=True,separators=(',',':'))+'\n');case_cost_path.chmod(0o600)
  if mutation=='changed_proof':case_cost['observation_binding']['forecast_total_cents']=max(0,case_cost['observation_binding']['forecast_total_cents']-1);case_cost_path.write_text(json.dumps(case_cost,sort_keys=True,separators=(',',':'))+'\n');case_cost_path.chmod(0o600)
  elif mutation=='changed_model':case_cost['rates_usd']['node_hour']='4.50';case_cost_path.write_text(json.dumps(case_cost,sort_keys=True,separators=(',',':'))+'\n');case_cost_path.chmod(0o600)
  elif mutation=='changed_config':
   sinks=next(k for k in provider.responses if k==cost_observation_argvs[0]);rows=json.loads(provider.responses[sinks]);rows.append({'name':'_Required','destination':'logging.googleapis.com/projects/axiom-502607/locations/global/buckets/_Required','disabled':False});provider.responses[sinks]=json.dumps(rows,sort_keys=True,separators=(',',':')).encode()
  elif mutation=='volatile_metadata':
   cluster_key=next(k for k in provider.responses if k[:3]==('gcloud','container','clusters'));cluster=json.loads(provider.responses[cluster_key]);cluster['resourceVersion']='volatile-change-1';provider.responses[cluster_key]=json.dumps(cluster,sort_keys=True,separators=(',',':')).encode()
  elif mutation=='unsafe_receipt_mode':receipt_path.chmod(0o644)
  elif mutation=='lowered_forecast_proof':case_cost['observation_binding']['forecast_total_cents']=0;case_cost_path.write_text(json.dumps(case_cost,sort_keys=True,separators=(',',':'))+'\n');case_cost_path.chmod(0o600)
  provider.calls=[];provider.deadlines=[];context=None;second_error=None
  try:context=cost_contract.admit_run(case_args,provider=provider,clock_ns=clock)
  except Exception as exc:second_error=type(exc).__name__+': '+str(exc)
  second_calls=list(provider.calls);wanted={'changed_proof':'controller cost observation binding mismatch','changed_model':'cost observation configuration or proof changed','changed_config':'cost observation configuration or proof changed','unsafe_receipt_mode':'mode','lowered_forecast_proof':'controller cost observation binding mismatch'}
  passed=bool(mutation=='volatile_metadata' and second_error is None and context is not None and context.cost_cents<=1000 and len(second_calls)==19 and provider.write_attempts==0) if mutation=='volatile_metadata' else bool(first_ok and second_error and wanted[mutation] in second_error and len(second_calls)==19 and provider.write_attempts==0)
 else:second_error=None;second_calls=[];context=None;passed=False
 cost_matrix_results.append({'name':case_name,'kind':mutation,'first_observation_passed':first_ok,'first_read_count':len(first_calls),'second_exit':0 if context is not None else 1,'second_diagnostic':second_error,'second_read_count':len(second_calls),'provider_writes':provider.write_attempts,'case_passed':passed})
for case_name,mutation in [('changed_cost_proof','changed_proof'),('changed_forecast_model','changed_model'),('changed_telemetry_configuration','changed_config'),('volatile_metadata_only','volatile_metadata'),('unsafe_cost_receipt_mode','unsafe_receipt_mode'),('lowered_forecast_proof','lowered_forecast_proof')]:run_bound_cost_case(case_name,mutation)
cost_missing_receipt=not cost_receipt_exists
cost_unbound_inputs=not any(k in cost_input for k in ('observation_sha256','observation_receipt_sha256','forecast_model_sha256'))
cost_no_observation_reads=not any(argv in cost_provider.calls for argv in cost_observation_argvs)
cost_gap_confirmed=bool(runtime_positive and cost_actual_exit==0 and cost_context is not None and cost_context.cost_cents==67 and cost_missing_receipt and cost_unbound_inputs and cost_no_observation_reads and len(cost_provider.calls)==9 and cost_provider.write_attempts==0 and cost_provider.fixture_error is None and {'SYSTEM_COMPONENTS','WORKLOADS'}<=set(cost_log_components) and cost_gmp)
cost_stage={'schema':'faberline.aw.sift-pilot.qa-cost-observation-stage.v1','source_main_positive_preceded_probe':runtime_positive,'actual_admit_run_exit':cost_actual_exit,'actual_admit_run_error':cost_error,'actual_admission_cost_cents':getattr(cost_context,'cost_cents',None),'actual_provider_read_count':len(cost_provider.calls),'actual_named_observation_reads':sum(argv in cost_provider.calls for argv in cost_observation_argvs),'provider_unlisted_argv_count':0 if cost_provider.fixture_error is None else 1,'provider_write_attempts':cost_provider.write_attempts,'enabled_logging_components':cost_log_components,'managed_prometheus_enabled':cost_gmp,'curated_cadvisor_kubelet_cadence_seconds':30,'model_assumptions':cost_expected_assumptions,'existing_ceiling_evidence_basis':cost_old_evidence_basis,'cost_observation_receipt_path':'<receipt-dir>/cost-observation.json','cost_observation_receipt_exists':cost_receipt_exists,'cost_input_has_observation_binding':not cost_unbound_inputs,'original_deadline_delta_ns':(json.loads((cost_rec/'pilot-deadline.json').read_text())['deadline_monotonic_ns']-json.loads((cost_rec/'pilot-deadline.json').read_text())['started_monotonic_ns']) if (cost_rec/'pilot-deadline.json').is_file() else None,'resource_creates':0,'runner_calls':0,'genuine_missing_receipt_binding_red':cost_gap_confirmed,'first_observation_passed':cost_first_passed,'bound_retry_passed':cost_retry_passed,'matrix_results':cost_matrix_results,'matrix_passed':len(cost_matrix_results)==14 and all(x.get('case_passed') for x in cost_matrix_results),'case_passed':bool(cost_first_passed and cost_retry_passed and len(cost_matrix_results)==14 and all(x.get('case_passed') for x in cost_matrix_results))}
cost_stage.update({'first_observation_passed':cost_first_passed,'bound_retry_passed':cost_retry_passed,'matrix_results':cost_matrix_results,'matrix_expected':14,'matrix_passed':len(cost_matrix_results)==14 and all(x.get('case_passed') for x in cost_matrix_results),'cost_input_has_observation_binding':bool(cost_input.get('observation_binding')),'deadline_unchanged_across_retry':cost_deadline_before==cost_deadline_after,'forecast_cents':getattr(cost_context,'cost_cents',None),'default_logging_shape':{'sink_rows':1,'metric_rows':1,'bucket_names':['projects/axiom-502607/locations/global/buckets/_Required','projects/axiom-502607/locations/global/buckets/_Default'],'required_retention_days':400,'default_retention_days':30,'required_bucket_storage_charge':0,'paid_log_forecast_bytes':134217728},'runtime_path':{'actual_selected_python':shutil.which('python3',path=env['PATH']),'python_version':subprocess.check_output([shutil.which('python3',path=env['PATH']),'-c','import sys;print(sys.version.split()[0])'],text=True).strip(),'parent_python_version':sys.version.split()[0],'no_global_clock_patch':True}})
cost_stage_binding={'schema':'faberline.aw.sift-pilot.qa-cost-observation-provider-binding.v1','assignment_sha256':'063c3ac3ff5af3bffa7287e9a4ed5a66f56169a069ae3262ff92b958cb7cdeb2','actual_main_positive':{'exit':proc.returncode,'provider_calls':len(calls),'matched_source_acks':len(transitions),'unique_transitions':len(set(x['request']['request_id'] for x in transitions)),'safe_run_receipt':bool(safe_run_receipt),'artifact_index_raw_sha256_matches_receipt':bool(safe_run_receipt and artifact_index_sha==safe_run_receipt.get('artifact_index_sha256'))},'cost_observation_probe':cost_stage,'accepted_argv':{'existing_admission':[list(x) for x in cost_responses if x not in cost_observation_argvs],'new_named_observation_reads':[list(x) for x in cost_observation_argvs],'returned_from_existing_source':[list(x) for x in cost_provider.calls]},'synthetic_observation_response_sha256':{json.dumps(list(argv),separators=(',',':')):sha(value) for argv,value in zip(cost_observation_argvs,[cost_responses[x] for x in cost_observation_argvs])},'synthetic_shape_summary':{'cluster_logging_components':cost_log_components,'managed_prometheus_enabled':cost_gmp,'gmp_public_operatorconfig':'default config; no custom superseding scrape','podmonitorings':0,'clusterpodmonitorings':0,'clusternodemonitorings':0,'otelcollectors':0,'instrumentations':0,'mutatingwebhooks':0,'metric_fact_sha256':'e034fc6fc313cbf57e1e2460f592734003c385bfdcd7db00b4692da757b7b35f','forecast_model_sha256':'d02c555f75b88ca2eae848de7bd89a7ee65eddb10c764cdabd8bcd7c69673e79','frozen_topology':{'bare_pods':1,'regular_containers':3,'init_containers':1,'requested_server_restarts':2}},'no_real_cloud_private_or_callbacks':True}
cost_binding_path=pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-cost-observation-provider-binding.json');cost_binding_path.write_text(json.dumps(cost_stage_binding,sort_keys=True,separators=(',',':'))+'\n')
cost_stage_path=pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-cost-observation-stage.json');cost_stage_path.write_text(json.dumps(cost_stage,sort_keys=True,separators=(',',':'))+'\n')
admission_report_path=pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-admission-canonical-path-report.json');admission_report=json.loads(admission_report_path.read_text())
if cost_gap_confirmed:
 admission_report['admission_stage_failures']=int(admission_report.get('admission_stage_failures',0))+1;admission_report['command_exit_code']=int(admission_report.get('command_exit_code',0))+1;admission_report['assertion_failures']=int(admission_report.get('assertion_failures',0))+1;admission_report.setdefault('failure_list',[]).append('cost observation missing: enabled telemetry admission returned without a bound redacted observation receipt')
admission_report['cost_observation_case']=cost_stage;admission_report['cost_observation_binding_path']=str(cost_binding_path);admission_report_path.write_text(json.dumps(admission_report,sort_keys=True,separators=(',',':'))+'\n')
cost_report_path=pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-cost-observation-report.json')
cost_report={'schema':'faberline.aw.sift-pilot.qa-cost-observation-report.v1','assignment_sha256':'063c3ac3ff5af3bffa7287e9a4ed5a66f56169a069ae3262ff92b958cb7cdeb2','command':'PYTHONDONTWRITEBYTECODE=1 bash acceptance/gcp/tests/sift_pilot_safety.sh','actual_safety_exit_expected_after_preserved_verify_cleanup_gaps':3,'worktree':str(root),'owned_paths':['acceptance/gcp/tests/sift_pilot_safety.sh'],'actual_main_positive_exit':proc.returncode,'actual_main_positive_passed':runtime_positive,'preserved_prepare_cases':34,'preserved_admission_cases':6,'preserved_stdio_v2_cases':7,'preserved_runtime_controls':14,'preserved_image_controls':3,'enabled_curated_forecast_case':{'logging_components':cost_log_components,'managed_prometheus':cost_gmp,'cadence_seconds':30,'assumptions':cost_expected_assumptions,'family_multiplicity_assumption_label':'forecast_assumption','live_forecast_passed':False},'cost_observation_gap':{'actual_admit_run_exit':cost_actual_exit,'returned_cost_cents':getattr(cost_context,'cost_cents',None),'observation_reads':cost_stage['actual_named_observation_reads'],'provider_reads':cost_stage['actual_provider_read_count'],'receipt_exists':cost_receipt_exists,'input_bound_to_observation':not cost_unbound_inputs,'red_confirmed':cost_gap_confirmed,'exact_gap':'admit_run accepts the enabled telemetry fixture from the existing nine-read prefix, without the ten named telemetry observations, cost-observation.json, or an observation/model binding in controller-cost-inputs.json'},'mandatory_gaps':['verify','cleanup'],'full_phase_acceptance':False,'report_path':str(cost_report_path),'provider_binding_path':str(cost_binding_path),'no_cloud_or_network':True,'no_real_private_data_or_callbacks':True}
cost_report_path.write_text(json.dumps(cost_report,sort_keys=True,separators=(',',':'))+'\n')
expected_run_bindings={'admission_reads':[{'argv':argv,'response_sha256':sha((obs/name).read_bytes()),'response_file':name} for argv,name in allowed],'namespace_absence_argv':['kubectl','get','namespace',ns,'-o','json'],'owned_namespace_label_values':owner_labels,'namespace_create_argv_template':['kubectl','create','--request-timeout=30s','-f','<persisted-owned-manifest>','-o','json'],'pod_read_argv_template':['kubectl','get','pod',podname,'-n',ns,'-o','json'],'fixed_runner_argv':['python3','/opt/sift-pilot/run.py','--input','/work/control/run-input.json','--output','/work/control/run-result.json'],'fixed_helper_argv':['python3','/opt/sift-pilot/server-control.py','--input','/work/control/control-input.json','--output','/work/control/control-result.json'],'restart_order':['pause-1','resume-1','pause-2','resume-2'],'all_unlisted_argv':'reject before any effect'}
provider_binding={'schema':'faberline.aw.sift-pilot.qa-run-restart-provider-binding.v1','assignment_sha256':'8f21754900b02e59e8cb387c9eceda1bc312b4cdd558ba8e7092efc308fbbe5d','callbacks':{'run_py_sha256':'4a25933c40de483a0ded24755892b70777462f3127bf36ed0cd5a56f4afc28ff','server_control_py_sha256':'4856d33eb8af8d18cef830a1d5f5325852b20d1dfed16cb698bd0d5a352323b6'},'fixtures':{'source_protocol':'UUID request from independent blocking runner; same-ID ACK required; request stays present until next phase','source_request_ids':[c['pause']['request']['request_id'] for c in chains]+[c['resume']['request']['request_id'] for c in chains],'paced_seconds':[0,900],'restart_chains':2,'inner_evidence_file_count':len(file_index),'packet_bytes':len(evidence_bytes),'packet_sha256':sha(evidence_bytes),'packet_compressed_cap_bytes':536870912,'host_index_schema':artifact_index['schema'],'host_index_files':artifact_index['files']},'actual_admission_probe':{'argv':command,'exit_code':proc.returncode,'stdout':proc.stdout,'stderr':proc.stderr,'provider_calls':calls,'read_count':len(calls),'writes':owned_sequence,'deadline':deadline,'terminal_receipts':terminal_receipts,'observed_restart_chains':0},'finite_provider_contract':{'admission_reads':expected_run_bindings['admission_reads'],'namespace_absence':{'argv':expected_run_bindings['namespace_absence_argv'],'synthetic_exit_code':1,'stderr':'Error from server (NotFound): namespaces "'+ns+'" not found\n','effect':'none'},'namespace_create':{'argv_template':expected_run_bindings['namespace_create_argv_template'],'request_labels':owner_labels,'response':namespace_fixture,'effect':'one namespace create only'},'namespace_readback':{'argv':expected_run_bindings['namespace_absence_argv'],'response':namespace_fixture,'effect':'read only'},'pod_snapshots':{'argv_template':expected_run_bindings['pod_read_argv_template'],'responses':[x for x in fixture['pod_snapshots']],'effect':'read only; restart counts 0, 1, 2'},'gnu_proof':fixture['gnu_binary_proof'],'runner':{'argv':expected_run_bindings['fixed_runner_argv'],'input':run_input,'exit_code':0,'stdout':'','stderr':'','result':run_result,'artifact_transport':{'path':'evidence.tar.gz','sha256':outer_artifact['sha256'],'bytes':len(evidence_bytes)}},'restart_transitions':[{'order':name,'request':c[action]['request'],'request_file_persists_for_duplicate_poll':action=='pause','unchanged_poll_observations':2 if action=='pause' else 0,'control_input':c[action]['control_input'],'helper_argv':expected_run_bindings['fixed_helper_argv'],'control_result':c[action]['control_result'],'ack':c[action]['ack'],'helper_actions':1} for name,c,action in [('pause-1',chains[0],'pause'),('resume-1',chains[0],'resume'),('pause-2',chains[1],'pause'),('resume-2',chains[1],'resume')]],'safe_terminal_receipt':fixture['expected_safe_run_receipt'],'deadline_ns':5400000000000,'deny_unlisted_argv_or_resources':True},'unlisted_argv_policy':'reject before effect','synthetic_only':True,'no_callback_execution':True}
(runroot/'expected-fixtures.json').write_text(json.dumps({'fixture':fixture,'fake_provider_binding':expected_run_bindings},sort_keys=True,separators=(',',':'))+'\n')
provider_binding_path=pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-run-restart-provider-binding.json');provider_binding_bytes=(json.dumps(provider_binding,sort_keys=True,separators=(',',':'))+'\n').encode();provider_binding_path.write_bytes(provider_binding_bytes)
prior_gate=json.loads(pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-stdio-v2-render-report.json').read_text()); admission_gate=json.loads(pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-admission-canonical-path-report.json').read_text())
prior_gate=json.loads(pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-stdio-v2-render-report.json').read_text()); admission_gate=json.loads(pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-admission-canonical-path-report.json').read_text())
provider_binding.update({'schema':'faberline.aw.sift-pilot.qa-run-restart-runtime-binding.v1','assignment_sha256':'47008f28684cc417d1e81e794d244e0eab6ffcde19cb80f0725a067aaa541529','actual_run':{'cli_argv':command,'exit_code':proc.returncode,'stdout':proc.stdout,'stderr':proc.stderr,'synthetic_provider_call_count':len(calls),'admission_read_count':len(admission_calls),'admission_reads_exact':len(admission_calls)==19 and [x['argv'] for x in admission_calls]==expected_reads,'provider_exit_97_count':sum(x['returncode']==97 for x in calls),'namespace_not_found_calls':len(namespace_absence_calls),'resource_creates':creates,'runner_call_count':len(runner_calls),'restart_helper_call_count':len(callback_calls),'request_poll_call_count':len(poll_calls),'actual_restart_transitions':transitions,'pod_snapshots':pod_snapshots,'safe_terminal_receipt':safe_run_receipt,'receipt_files':receipt_names,'artifact_files':artifact_names,'deadline':deadline,'actual_base_passed':runtime_positive,'immutable_ownership_helper_executed':True,'immutable_supervisor_executed':proc.returncode==0 and safe_run_receipt is not None},'main_cost_observation_handshake':main_handshake,'actual_mutation_results':runtime_mutation_results,'mutation_acceptance_counted':sum(1 for x in runtime_mutation_results if x.get('case_passed')),'mutations_status':'executed against actual main until first source or oracle mismatch'}); provider_binding_path=pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-run-restart-runtime-provider-binding.json'); provider_binding_bytes=(json.dumps(provider_binding,sort_keys=True,separators=(',',':'))+'\n').encode(); provider_binding_path.write_bytes(provider_binding_bytes)
report={'schema':'faberline.aw.sift-pilot.qa-run-restart-runtime-report.v1','assignment_sha256':'47008f28684cc417d1e81e794d244e0eab6ffcde19cb80f0725a067aaa541529','safety_command':'PYTHONDONTWRITEBYTECODE=1 bash acceptance/gcp/tests/sift_pilot_safety.sh','actual_safety_command_exit_code':2+sum(1 for x in runtime_mutation_results if x.get('executed') and not x.get('case_passed'))+sum(1 for x in runtime_mutation_results if not x.get('executed')),'preserved_prepare_cases':34,'preserved_admission_cases':len(admission_gate['admission_cases']),'preserved_stdio_v2_cases':len(prior_gate['actual_cases']),'failure_list':['missing positive verify runtime fixture','missing positive cleanup runtime fixture'],'fixture':'complete canonical synthetic run fixture with real CLI, supervisor, ownership helper, five namespaced resource creates, one runner and four control transitions','synthetic_fixture_self_check':fixture_ok,'actual_run_positive_passed':runtime_positive,'full_run_restart_acceptance':False,'source_protocol_mismatch':{'file':'acceptance/gcp/scripts/sift-pilot-contract.py','request_id_line':423,'request_write_line':427,'helper_invoke_line':429,'seen_id_check_line':437,'finding':'main creates request IDs with uuid.uuid4 directly, writes its local request payload, and invokes the helper before checking its local seen set; no request-ID injection seam or host read of incoming request.json exists. A fake-side rejection of mutated request data is not valid proof of real worker rejection.'},'actual_cli_exit':proc.returncode,'actual_cli_stdout':proc.stdout,'actual_cli_stderr':proc.stderr,'admission_reads':len(admission_calls),'admission_reads_exact':len(admission_calls)==9 and [x['argv'] for x in admission_calls]==expected_reads,'all_fakes_rejected_unlisted_argv':sum(x['returncode']==97 for x in calls)==0,'provider_call_count':len(calls),'namespace_absence_calls':len(namespace_absence_calls),'created_resource_kinds':[x['kind'] for x in creates],'runner_calls':len(runner_calls),'restart_helper_calls':len(callback_calls),'unchanged_request_polls':len(poll_calls),'actual_transition_count':len(transitions),'actual_restart_transitions':transitions,'actual_pod_restart_counts':observed_restart_counts,'safe_terminal_receipt':safe_run_receipt,'artifact_names_after_run':artifact_names,'deadline_delta_ns':(deadline['deadline_monotonic_ns']-deadline['started_monotonic_ns']) if deadline else None,'deadline_is_5400_seconds':bool(deadline and deadline['deadline_monotonic_ns']-deadline['started_monotonic_ns']==5400000000000),'provider_binding_path':str(provider_binding_path),'provider_binding_sha256':sha(provider_binding_bytes),'negative_mutations':negative_mutation_fixtures,'negative_mutations_executed':any(x['executed'] for x in runtime_mutation_results),'negative_mutations_counted':sum(1 for x in runtime_mutation_results if x.get('case_passed')),'runtime_mutation_results':runtime_mutation_results,'runtime_mutation_failures':[x['name'] for x in runtime_mutation_results if x.get('executed') and not x.get('case_passed')],'runtime_mutations_unexecuted':[x['name'] for x in runtime_mutation_results if not x.get('executed')],'negative_mutations_not_run_reason':'Request replay remains uncounted: the current test-local fake rejects its injected request, which does not prove real worker rejection. The actual main has no request-ID injection seam; see source_protocol_mismatch and provider binding call prefix.','interface_mismatch':'request replay needs a test-local request-ID generation seam or an independently executable immutable remote worker; do not count fake-side rejection.','check_registration':{'safety_call_present':True,'unit_call_present':True,'check_script_changed':False},'candidate_or_cloud_accepted':False}

pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-run-restart-runtime-report.json').write_text(json.dumps(report,sort_keys=True,separators=(',',':'))+'\n')
source_binding_path=pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-run-source-handoff-provider-binding.json')
source_report_path=pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-run-source-handoff-report.json')
source_binding={'schema':'faberline.aw.sift-pilot.qa-run-source-handoff-provider-binding.v1','assignment_sha256':'770c848243d91847b0c082662b8c9305d06850d07ac8387ef287d509ee99cf45','phase_addenda':['e05b1a7c8c9245d89f07583d404a16642fb1629fcbe1d20dc4d34699608e11f2','7f4f86adfc45ffdf007e6652aec338b5a2436ced5fa14148a10bd535b4cb1d4f'],'source_pins':{'contract':'742478137dc8695cac33995cdc743f1d9d29143b5343d1c96334ca6d680f4195','run_py_protocol':'4a25933c40de483a0ded24755892b70777462f3127bf36ed0cd5a56f4afc28ff','server_control_protocol':'4856d33eb8af8d18cef830a1d5f5325852b20d1dfed16cb698bd0d5a352323b6','ownership':'69c3095b2300f3113849ab74dd23e6bd25e36c352ff8ee6b7a2bc9fcfd164d77','supervisor':'ccfd0fe366b31cfee458c3c63e1ebf2a843f93bfd373d19e3ca3e4e7ce6853a3'},'source_protocol':{'request_owner':'source runner','request_path':'/work/control/request.json','ack_path':'/work/control/ack.json','request_id':'independent uuid4 hex','ack_match':'same ID and all request fields','source_result_files':['/work/control/run-result.json','/work/artifacts/evidence.tar.gz'],'pod_artifact_index':False,'compressed_packet':{'bytes':len(evidence_bytes),'sha256':sha(evidence_bytes),'cap_bytes':536870912,'over_1_mib':len(evidence_bytes)>1048576},'private_host_index_expected':{'schema':'faberline.aw.sift-pilot.artifact-index.v1','descriptor_sha256':ds,'source_commit':source,'main_image_digest':digest,'files':[outer_artifact]}},'actual_run':{'argv':command,'exit':proc.returncode,'stdout':proc.stdout,'stderr':proc.stderr,'provider_calls':len(calls),'admission_reads':len(admission_calls),'resource_creates':[x['kind'] for x in creates],'runner_invocations':len(runner_calls),'helper_invocations':len(callback_calls),'request_readbacks':len(poll_calls),'host_transitions':transitions,'pod_observations':[{'uid':p['metadata']['uid'],'node':p['spec']['nodeName'],'ready':next((c['status'] for c in p['status']['conditions'] if c['type']=='Ready'),None),'server_ready':next((x['ready'] for x in p['status']['containerStatuses'] if x['name']=='server'),None),'restart_count':next((x['restartCount'] for x in p['status']['containerStatuses'] if x['name']=='server'),None),'server_image_id':next((x.get('imageID') for x in p['status']['containerStatuses'] if x['name']=='server'),None)} for p in pod_snapshots],'terminal_receipts':terminal_receipts,'host_artifacts':artifact_names,'outer_deadline':deadline,'runner_call':[{'exit':x['returncode'],'stderr':x['stderr']} for x in source_runner_calls],'provider_prefix':[{'argv':x['argv'],'exit':x['returncode'],'stderr':x['stderr']} for x in calls[:min(24,len(calls))]],'unlisted_argv_count':sum(1 for x in calls if x['returncode']==97)},'source_runner':{'events':source_events,'terminal_observation':source_runner_observation,'host_request_overwrites':host_request_overwrites,'ack_id_observations':ack_observations},'future_phase_responses':{'paused_state':{'pod_uid':pod_uid,'node_uid':approved_node_uid if 'approved_node_uid' in globals() else None,'pod_ready':False,'server_ready':False,'restart_count':0,'receiver_ready':True,'control_helper_ready':True},'recovery_queue':[{'pod_ready':False,'server_ready':False,'restart_count':0},{'pod_ready':False,'server_ready':False,'restart_count':1},{'pod_ready':True,'server_ready':True,'restart_count':1}],'server_image_spec':'asia-east1-docker.pkg.dev/axiom-502607/courier/sift-pilot-a605ae3-20261003@sha256:dfef76dca3496fe671b94260998c773fd18756827674550e4df34df15d577b15','server_image_id':'containerd://asia-east1-docker.pkg.dev/axiom-502607/courier/sift-pilot-a605ae3-20261003@sha256:dfef76dca3496fe671b94260998c773fd18756827674550e4df34df15d577b15','runtime_image_negative_controls':['wrong digest','wrong explicit repository']},'limits':{'inner_synthetic_file_count':len(file_index),'host_index_row_count':len(artifact_index['files']),'network_or_cloud_calls':0,'real_private_input_reads':0,'source_callback_files_executed':0}}
source_binding['readiness_probe']={'cli_argv':phase_command,'exit':phase_proc.returncode,'stdout':phase_proc.stdout,'stderr':phase_proc.stderr,'provider_call_count':len(phase_calls),'helper_calls':len(phase_callbacks),'ack_writes':len(phase_ack_writes),'control_transitions':phase_transitions,'source_events':phase_events,'host_request_overwrites':phase_overwrites,'ack_id_observations':phase_acks,'pod_states':[{'pod_uid':p['metadata']['uid'],'node_name':p['spec']['nodeName'],'ready':next((c['status'] for c in p['status']['conditions'] if c['type']=='Ready'),None),'server_ready':next((x['ready'] for x in p['status']['containerStatuses'] if x['name']=='server'),None),'restart_count':next((x['restartCount'] for x in p['status']['containerStatuses'] if x['name']=='server'),None),'auxiliary_ready':all(x['ready'] is True for x in p['status']['containerStatuses'] if x['name'] in ('receiver','control-helper')),'server_image_id':next((x.get('imageID') for x in p['status']['containerStatuses'] if x['name']=='server'),None)} for p in phase_pods],'source_runner_observation':phase_runner_observation,'available_recovery_responses':[{'pod_ready':False,'server_ready':False,'restart_count':0},{'pod_ready':False,'server_ready':False,'restart_count':1},{'pod_ready':True,'server_ready':True,'restart_count':1}],'recovery_responses_observed':sum(1 for p in phase_pods if p['status']['conditions'][0]['status']=='False' and p['status']['containerStatuses'][0]['restartCount']>0)}
source_binding_bytes=(json.dumps(source_binding,sort_keys=True,separators=(',',':'))+'\n').encode();source_binding_path.write_bytes(source_binding_bytes)
source_failures=[]
if not runtime_positive: source_failures.append('source request/ACK and bounded packet-to-host-index positive missing')
source_failures.extend(['missing positive verify runtime fixture','missing positive cleanup runtime fixture'])
source_report={'schema':'faberline.aw.sift-pilot.qa-run-source-handoff-report.v1','assignment_sha256':'770c848243d91847b0c082662b8c9305d06850d07ac8387ef287d509ee99cf45','phase_addendum_shas':['e05b1a7c8c9245d89f07583d404a16642fb1629fcbe1d20dc4d34699608e11f2','7f4f86adfc45ffdf007e6652aec338b5a2436ced5fa14148a10bd535b4cb1d4f'],'safety_command':'PYTHONDONTWRITEBYTECODE=1 bash acceptance/gcp/tests/sift_pilot_safety.sh','actual_safety_command_exit_code':3,'actual_cli_exit':proc.returncode,'actual_run_positive_passed':runtime_positive,'full_run_restart_acceptance':False,'preserved_prepare_cases':34,'preserved_admission_cases':len(admission_gate['admission_cases']),'preserved_stdio_v2_cases':len(prior_gate['actual_cases']),'required_runtime_controls':14,'runtime_controls_counted':0,'runtime_controls_status':'pending because the faithful source-owned baseline is red','failure_list':source_failures,'diagnostic':proc.stderr.strip() or proc.stdout.strip(),'source_requests_emitted':sum(1 for x in source_events if x.get('event')=='source_request_written'),'host_overwrites':len(host_request_overwrites),'nonmatching_acks':sum(1 for x in ack_observations if not x.get('same_id')),'matched_source_acks':sum(1 for x in source_events if x.get('event')=='source_ack_matched'),'runner_result_emitted':bool(source_runner_observation and source_runner_observation.get('run_result_emitted')),'packet_emitted':bool(source_runner_observation and source_runner_observation.get('packet_emitted')),'pod_artifact_index_emitted':False,'synthetic_packet_bytes':len(evidence_bytes),'synthetic_packet_sha256':sha(evidence_bytes),'packet_under_536870912_cap':len(evidence_bytes)<=536870912,'expected_private_host_index_rows':1,'actual_host_index_present':'artifact-index.json' in artifact_names,'source_runner_observation':source_runner_observation,'readiness_probe':{'exit':phase_proc.returncode,'diagnostic':phase_proc.stderr.strip() or phase_proc.stdout.strip(),'pod_states':[{'pod_uid':p['metadata']['uid'],'node_name':p['spec']['nodeName'],'pod_ready':next((c['status'] for c in p['status']['conditions'] if c['type']=='Ready'),None),'server_ready':next((x['ready'] for x in p['status']['containerStatuses'] if x['name']=='server'),None),'restart_count':next((x['restartCount'] for x in p['status']['containerStatuses'] if x['name']=='server'),None),'auxiliary_ready':all(x['ready'] is True for x in p['status']['containerStatuses'] if x['name'] in ('receiver','control-helper'))} for p in phase_pods],'helper_calls':len(phase_callbacks),'ack_writes':len(phase_ack_writes),'recovery_responses_available':3,'recovery_responses_observed':sum(1 for p in phase_pods if p['status']['conditions'][0]['status']=='False' and p['status']['containerStatuses'][0]['restartCount']>0)},'runtime_image_controls_pending':['wrong observed digest','wrong explicit repository'],'binding_path':str(source_binding_path),'binding_sha256':hashlib.sha256(source_binding_bytes).hexdigest(),'check_registration':{'check_sh_unchanged':True,'safety_registration_preserved':True},'candidate_or_cloud_accepted':False}
source_report_path.write_text(json.dumps(source_report,sort_keys=True,separators=(',',':'))+'\n')
runtime_assignment='e3f5b2abe9f8c2745bccb8b9871bd9c71d1f45d1aaa8cdf492c0aee100492e6a'
runtime_report_path=pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-cost-compatible-runtime-report.json')
runtime_binding_path=pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-cost-compatible-runtime-provider-binding.json')
run_index_path=art/'artifact-index.json';run_index_raw=run_index_path.read_bytes() if run_index_path.is_file() else b'';run_index=json.loads(run_index_raw) if run_index_raw else None
image_failures=[x['name'] for x in runtime_image_positive_results if not x['case_passed']]
runtime_control_names=[x['name'] for x in negative_mutation_fixtures] if 'negative_mutation_fixtures' in globals() else []
runtime_control_results=runtime_mutation_results if 'runtime_mutation_results' in globals() else []
runtime_control_summary=[{k:x.get(k) for k in ('name','actual_exit','expected_diagnostic','case_passed')} for x in runtime_control_results]
runtime_image_summary=[{k:x.get(k) for k in ('name','image_id','expected','actual_exit','case_passed','actual_image_guard')} for x in runtime_image_positive_results]
cost_control_summary=[{k:x.get(k) for k in ('name','case_passed','diagnostic','second_diagnostic')} for x in cost_matrix_results]
image_binding={'schema':'faberline.aw.sift-pilot.qa-run-source-runtime-provider-binding.v1','assignment_sha256':runtime_assignment,'source_image_representation_addendum_sha256':'6456987279bdbbecde9d28d420fcaf3ef7dd023b95397956ed2b9ae9aed47b02','source_pins':{'contract':'31f12c9e49f74bc4967c683af88ce6113290975650d58b081fa50b6d50ce3e36','entry':'3d355c563bc97d0d12814ca0ea0abdaea6634dc37ab590c0ca883c3dca65d4da','unit':'75dd2aca168073a98fdc25e124d22417404f99b7b38ed2f51b9e3490a69d246f'},'actual_main_positive':{'argv':command,'exit':proc.returncode,'stderr':proc.stderr,'provider_call_count':len(calls),'provider_call_tail':[{'argv':x['argv'],'returncode':x['returncode'],'stderr':x['stderr'],'monotonic_ns':x['monotonic_ns']} for x in calls[-24:]],'ack_observations':ack_observations,'request_poll_observations':request_poll_observations,'source_runner_terminal':source_runner_observation,'resource_creates':[x['kind'] for x in creates],'source_requests':[x for x in source_events if x.get('event')=='source_request_written'],'source_ack_events':[x for x in source_events if x.get('event')=='source_ack_matched'],'unique_source_ids':len(set(x['request_id'] for x in source_events if x.get('event')=='source_ack_matched')),'unchanged_request_observations':sum(x.get('event')=='unchanged_completed_request_observed' for x in source_events),'host_request_overwrites':host_request_overwrites,'helper_transitions':transitions,'pod_states':snapshot_states,'semantic_snapshot_states_passed':semantic_snapshot_states,'deadline':deadline,'receipt':safe_run_receipt,'artifact_index':run_index,'artifact_index_raw_bytes':len(run_index_raw),'artifact_index_raw_sha256':sha(run_index_raw) if run_index_raw else None,'packet_bytes':len(evidence_bytes),'packet_sha256':sha(evidence_bytes),'packet_under_512_mib':len(evidence_bytes)<=536870912,'host_index_rows':len(run_index.get('files',[])) if run_index else None,'candidate_or_cloud_accepted':False},'runtime_image_shapes':runtime_image_positive_results,'runtime_negative_results':runtime_control_results,'runtime_negative_controls_expected':runtime_control_names,'runtime_negative_controls_counted':sum(bool(x.get('case_passed')) for x in runtime_control_results),'runtime_negative_controls_unexecuted':runtime_control_names[len(runtime_control_results):],'source_prefix_calls':runtime_image_positive_results[0].get('provider_prefix',[]) if runtime_image_positive_results else []}
clock_seam_path=pathlib.Path('/private/tmp/aw-sift-pilot-local/runtime-clock-seam.json');clock_seam=json.loads(clock_seam_path.read_text()) if clock_seam_path.is_file() else {}
image_binding['admission_clock_composition']={'scope':'internal admit_run dependency injection; not actual CLI','same_function_forward_positive':clock_seam.get('positive',{}),'backward_clock_case':clock_seam.get('backward',{})}
image_binding['actual_cli_cost_handshake']=main_handshake
image_binding['cost_observation_stage']=cost_stage
image_binding['cost_control_results']=cost_matrix_results
image_binding['runtime_path_provenance']={'selected_python':shutil.which('python3',path=env['PATH']),'selected_python_version':subprocess.check_output([shutil.which('python3',path=env['PATH']),'-c','import sys;print(sys.version.split()[0])'],text=True).strip(),'shell_driver_python':sys.version.split()[0],'previous_two_ack_timeout':'unsupported CPython 3.9.6 fixture; no timing transcript; cause unresolved; not claimed fixed by non-reproduction','global_clock_patch':False}
image_binding['source_pins']={'contract_sha256':sha(entry_path.with_name('sift-pilot-contract.py').read_bytes()),'entry_sha256':sha(entry_path.read_bytes()),'unit_sha256':sha(entry_path.with_name('test_sift_pilot_contract.py').read_bytes())}
image_binding_bytes=(json.dumps(image_binding,sort_keys=True,separators=(',',':'))+'\n').encode();runtime_binding_path.write_bytes(image_binding_bytes)
image_positive=bool(runtime_positive and not image_failures)
# The old system Python is a deliberate negative: the entry must stop at the
# shared-clock guard before it calls a provider or writes any receipt.
unsupported_bin=T/'unsupported-python-bin'; unsupported_bin.mkdir(exist_ok=True)
unsupported_python=pathlib.Path('/usr/bin/python3')
if not unsupported_python.is_file(): raise AssertionError('required system Python 3.9 fixture is unavailable')
(unsupported_bin/'python3').symlink_to(unsupported_python)
unsupported_root=runroot/'unsupported-python'; shutil.copytree(root,unsupported_root)
unsupported_receipts=unsupported_root/'receipts'; unsupported_artifacts=unsupported_root/'artifacts'
unsupported_desc=unsupported_root/'descriptor.json'; unsupported_private=unsupported_root/'private'
def fixture_tree_digest(path):
 return sorted((str(p.relative_to(path)), 'link:'+os.readlink(p) if p.is_symlink() else 'file:'+sha(p.read_bytes())) for p in path.rglob('*') if p.is_file() or p.is_symlink())
unsupported_before=fixture_tree_digest(unsupported_root)
unsupported_log=T/'unsupported-python-provider.log'; unsupported_log.write_text('')
unsupported_env=env.copy(); unsupported_env['PATH']=str(unsupported_bin)+os.pathsep+str(binpath)+os.pathsep+'/usr/bin:/bin'; unsupported_env['SIFT_PILOT_PRIVATE_ROOT']=str(unsupported_private); unsupported_env['RUN_FAKE_LOG']=str(unsupported_log)
unsupported_version=subprocess.check_output([str(unsupported_python),'-c','import sys;print(sys.version.split()[0])'],text=True).strip()
unsupported_argv=[str(entry_path),'run','--descriptor',str(unsupported_desc),'--receipt-dir',str(unsupported_receipts),'--artifact-dir',str(unsupported_artifacts)]
unsupported_proc=subprocess.run(unsupported_argv,capture_output=True,text=True,env=unsupported_env)
unsupported_calls=unsupported_log.read_text().splitlines()
unsupported_unchanged=unsupported_before==fixture_tree_digest(unsupported_root)
unsupported_python_guard=(unsupported_version.startswith('3.9.') and unsupported_proc.returncode==1 and 'macOS runtime requires Python 3.10 or newer for shared monotonic deadlines' in unsupported_proc.stderr and not unsupported_calls and unsupported_unchanged)
image_binding['unsupported_system_python_probe']={'argv':unsupported_argv,'python':str(unsupported_python),'version':unsupported_version,'exit':unsupported_proc.returncode,'stderr':unsupported_proc.stderr.strip(),'provider_call_count':len(unsupported_calls),'fixture_tree_unchanged':unsupported_unchanged,'guard_passed':unsupported_python_guard}
image_binding_bytes=(json.dumps(image_binding,sort_keys=True,separators=(',',':'))+'\n').encode();runtime_binding_path.write_bytes(image_binding_bytes)
report={
 'schema':'faberline.aw.sift-pilot.qa-run-all-runtime-controls-report.v1','assignment_sha256':runtime_assignment,
 'actual_safety_command_exit_code':2 if runtime_positive and not image_failures and all(x.get('case_passed') for x in runtime_control_results) and cost_first_passed and cost_retry_passed and len(cost_matrix_results)==14 and all(x.get('case_passed') for x in cost_matrix_results) and unsupported_python_guard else 3,
 'preserved_cases':{'prepare':34,'admission':6,'stdio_v2':7},'run_restart_positive':runtime_positive,'actual_run_positive_passed':runtime_positive,
 'source_runtime_receipt':{'exit':proc.returncode,'provider_calls':len(calls),'matched_acks':len([x for x in source_events if x.get('event')=='source_ack_matched']),'unique_ids':len(set(x['request']['request_id'] for x in transitions)),'restarts':[x['restart_count_after'] for x in transitions],'pod_reads':len(pod_snapshots),'semantic_pause_recovery':semantic_snapshot_states,'raw_index_matches_receipt':bool(run_index and safe_run_receipt and sha(run_index_raw)==safe_run_receipt['artifact_index_sha256'])},
 'runtime_controls_expected':14,'runtime_controls_counted':sum(bool(x.get('case_passed')) for x in runtime_control_results if x.get('name') not in ('runtime_image_wrong_digest','runtime_image_wrong_repository','registry_wrong_tag','registry_wrong_image')),'runtime_controls_unexecuted':[n for n in runtime_control_names if not any(x.get('name')==n and x.get('case_passed') for x in runtime_control_results)],
 'runtime_controls':{'expected':14,'passed':sum(bool(x.get('case_passed')) for x in runtime_control_results if x.get('name') not in ('runtime_image_wrong_digest','runtime_image_wrong_repository','registry_wrong_tag','registry_wrong_image')),'cases':[x.get('name') for x in runtime_control_results if x.get('case_passed') and x.get('name') not in ('runtime_image_wrong_digest','runtime_image_wrong_repository','registry_wrong_tag','registry_wrong_image')]},
 'runtime_image_negative_controls_expected':3,'runtime_image_negative_controls_counted':sum(bool(x.get('case_passed')) for x in runtime_control_results if x.get('name') in ('runtime_image_wrong_digest','runtime_image_wrong_repository'))+sum(bool(x.get('case_passed')) for x in runtime_image_positive_results if x.get('name')=='unknown_runtime_prefix'),'approved_runtime_image_positives':[x for x in runtime_image_summary if x.get('expected')=='accept'],
 'runtime_images':{'rejections':{'expected':3,'passed':sum(bool(x.get('case_passed')) for x in runtime_control_results if x.get('name') in ('runtime_image_wrong_digest','runtime_image_wrong_repository'))+sum(bool(x.get('case_passed')) for x in runtime_image_positive_results if x.get('name')=='unknown_runtime_prefix'),'cases':['unknown prefix','wrong digest','wrong repository']},'approved_positives':[x.get('name') for x in runtime_image_positive_results if x.get('expected')=='accept']},
 'registry_controls_expected':2,'registry_controls_counted':sum(bool(x.get('case_passed')) for x in runtime_control_results if x.get('name') in ('registry_wrong_tag','registry_wrong_image')),
 'registry_rows':{'expected':2,'passed':sum(bool(x.get('case_passed')) for x in runtime_control_results if x.get('name') in ('registry_wrong_tag','registry_wrong_image')),'cases':['wrong tag','wrong image']},
 'cost_observation_first_passed':cost_first_passed,'cost_observation_bound_retry_passed':cost_retry_passed,'cost_matrix_expected':14,'cost_matrix_counted':sum(bool(x.get('case_passed')) for x in cost_matrix_results),'cost_matrix_unexecuted':[x.get('name') for x in cost_matrix_results if not x.get('case_passed')],
 'cost':{'first_observation':cost_first_passed,'bound_retry':cost_retry_passed,'forecast_cents':getattr(cost_context,'cost_cents',None),'matrix_expected':14,'matrix_passed':sum(bool(x.get('case_passed')) for x in cost_matrix_results),'matrix_cases':[x.get('name') for x in cost_matrix_results if x.get('case_passed')],'deadline_identity_preserved':main_handshake.get('same_deadline_file_identity'),'deadline_values_preserved':main_handshake.get('actual_cli_bound_retry',{}).get('same_deadline_values')},
 'unsupported_python':{'version':unsupported_version,'exit':unsupported_proc.returncode,'clock_guard':unsupported_python_guard,'provider_calls':len(unsupported_calls),'fixture_unchanged':unsupported_unchanged},
 'runtime_provenance':{'selected_python':shutil.which('python3',path=env['PATH']),'version':subprocess.check_output([shutil.which('python3',path=env['PATH']),'-c','import sys;print(sys.version.split()[0])'],text=True).strip(),'shell_driver_python':sys.version.split()[0],'global_clock_patch':False,'prior_two_ack_timeout':'CPython 3.9.6 fixture lacked timing transcript; cause unresolved; not claimed fixed by non-reproduction'},
 'backward_clock_scope':'internal admit_run injection; not CLI','full_phase_acceptance':False,'preserved_gaps':['verify positive','cleanup positive'],
 'provider_binding_path':str(runtime_binding_path),'provider_binding_sha256':hashlib.sha256(image_binding_bytes).hexdigest(),'report_path':str(runtime_report_path),
 'failure_list':image_failures+([] if cost_first_passed and cost_retry_passed else ['cost first-observation/bound-retry'])+([] if unsupported_python_guard else ['unsupported Python clock guard'])+['missing positive verify runtime fixture','missing positive cleanup runtime fixture'],
 'check_registration_unchanged':True,'no_cloud_or_network':True,'no_real_private_inputs_or_callbacks':True
}
runtime_report_path.write_text(json.dumps(report,sort_keys=True,separators=(',',':'))+'\n')
# Build a second, isolated verify fixture from the complete synthetic source-run
# protocol above. This checks archive and outer-result closure only; source
# callbacks and the frozen verifier are never executed.
verify_root=T/'archive-verify-actual-main'; verify_receipts=verify_root/'receipts'; verify_artifacts=verify_root/'artifacts'
verify_receipts.mkdir(parents=True,mode=0o700); verify_artifacts.mkdir(mode=0o700)
shutil.copytree(rec,verify_receipts,dirs_exist_ok=True); shutil.copytree(art,verify_artifacts,dirs_exist_ok=True)
verify_private=private
verify_descriptor=verify_root/'descriptor.json'; shutil.copyfile(desc,verify_descriptor); verify_descriptor.chmod(0o600)
verify_archive=verify_artifacts/'evidence.tar.gz'
verify_index_raw=(verify_artifacts/'artifact-index.json').read_bytes()
verify_receipt=json.loads((verify_receipts/'pilot-run-receipt.json').read_text())
assert verify_archive.read_bytes()==evidence_bytes and verify_receipt==safe_run_receipt
assert (verify_receipts/'controller-runtime-authorization.json').read_bytes()==(rec/'controller-runtime-authorization.json').read_bytes()
assert (verify_receipts/'pilot-deadline.json').read_bytes()==(rec/'pilot-deadline.json').read_bytes()
verify_deadline_copy=json.loads((verify_receipts/'pilot-deadline.json').read_text()) if (verify_receipts/'pilot-deadline.json').is_file() else None
verify_deadline_unchanged=(verify_deadline_copy==deadline and deadline is not None)
verify_authority_present=(verify_receipts/'controller-runtime-authorization.json').is_file()
assert stat.S_IMODE((verify_receipts/'pilot-run-receipt.json').stat().st_mode)==0o600
verify_gzip_ok=False; verify_tar_names=[]; verify_archive_closure=False
try:
 decoded=gzip.decompress(evidence_bytes); verify_gzip_ok=True
 with tarfile.open(fileobj=io.BytesIO(decoded),mode='r:') as archive:
  members=archive.getmembers(); verify_tar_names=[x.name for x in members]; parsed_manifest=json.loads(archive.extractfile(members[0]).read())
  inner=members[1:]
  verify_archive_closure=(1048576<len(evidence_bytes)<=536870912 and len(members)==len(file_index)+1==1833 and members[0].name=='manifest.json' and parsed_manifest==verify_manifest and len(set(verify_tar_names))==1833 and all(x.isfile() and not x.issym() and not x.islnk() and x.uid==0 and x.gid==0 and x.mode==0o600 for x in members) and [x.name for x in inner]==sorted(synthetic_files) and all(archive.extractfile(x).read()==synthetic_files[x.name] for x in inner) and all(x['sha256']==sha(synthetic_files[x['relative_path']]) and x['bytes']==len(synthetic_files[x['relative_path']]) for x in file_index))
except Exception as exc:
 verify_archive_error=type(exc).__name__+': '+str(exc)
else: verify_archive_error=None
verify_outer_result=(run_result.get('schema')=='faberline.aw.sift-pilot.run-output.v1' and run_result.get('phase')=='load' and run_result.get('descriptor_sha256')==ds and run_result.get('source_commit')==source and run_result.get('main_image_digest')==digest and run_result.get('production_accepted') is False and run_result.get('sent_items')==180000 and run_result.get('artifacts')==[outer_artifact] and outer_artifact=={'relative_path':'evidence.tar.gz','sha256':sha(evidence_bytes),'bytes':len(evidence_bytes)})
verify_tool_log=T/'archive-verify-provider.log'; verify_tool_log.write_text('')
verify_env=env.copy(); verify_env['PATH']=str(T/'python-runtime')+os.pathsep+str(binpath)+os.pathsep+verify_env['PATH']; verify_env['SIFT_PILOT_PRIVATE_ROOT']=str(verify_private); verify_env['RUN_FAKE_LOG']=str(verify_tool_log)
verify_argv=[str(entry_path),'verify','--descriptor',str(verify_descriptor),'--receipt-dir',str(verify_receipts),'--artifact-dir',str(verify_artifacts)]
verify_proc=subprocess.run(verify_argv,capture_output=True,text=True,env=verify_env)
verify_trace_path=verify_receipts/'.qa-verify-trace.jsonl'
verify_calls=[json.loads(x) for x in verify_trace_path.read_text().splitlines()] if verify_trace_path.is_file() else []
if verify_trace_path.exists(): verify_trace_path.unlink()
verify_success_path=verify_receipts/'pilot-verify-receipt.json'
verify_success=json.loads(verify_success_path.read_text()) if verify_success_path.is_file() else None
verify_temps_absent=not (verify_receipts/'.verify-input.json').exists() and not (verify_receipts/'.verify-output.json').exists()
verify_no_side_effects=not verify_tool_log.read_text()
verify_positive=(verify_proc.returncode==0 and len(verify_calls)==1 and verify_calls[0].get('mode')=='valid' and verify_success is not None and verify_success.get('observed_items')==180000 and verify_success.get('checks_passed')==12 and verify_success.get('restart_chains')==2 and verify_success.get('production_accepted') is False and verify_temps_absent and verify_no_side_effects)
verify_adapter_missing=not verify_positive
verify_checks=('complete_data','histograms','full_identities','native_collector_replay','error_recurrence','saved_queries','mute','https_retry_recovery','oracle_actual_writes','collector_manage_put_403','cross_project_get_403','container_restarts')
verify_binding_path=pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-archive-verify-provider-binding.json')
verify_binding={'schema':'faberline.aw.sift-pilot.qa-archive-verify-provider-binding.v1','assignment_sha256':'225f3ec2d8957be80710fd288716c6bb54320c0422b2d58c2a7ce1a0be2a3dc9','source_pins':{'run.py':'4a25933c40de483a0ded24755892b70777462f3127bf36ed0cd5a56f4afc28ff','common.py':'45988941502a66277932a8d71e64bdc084974f211a619a9b782109a6cb2545c1','verify.py':'502055381f1eb34794a7277f83bf15645809d0d9714e7ada70daf1cc655165a8','contract.py':'a0923354981993d0e293a68e06ebfbbea7287c83c38751c753c1d04c0003a195','entry.py':'3d355c563bc97d0d12814ca0ea0abdaea6634dc37ab590c0ca883c3dca65d4da'},'synthetic_archive':{'compression':'gzip','ustar':True,'gzip_crc_checked_by_decompress':verify_gzip_ok,'archive_closure_passed':verify_archive_closure,'archive_error':verify_archive_error,'inner_file_count':len(file_index),'inner_file_index':file_index,'archive_sha256':sha(evidence_bytes),'archive_bytes':len(evidence_bytes),'outer_source_result':run_result,'outer_result_passed':verify_outer_result,'deadline_original':verify_deadline_copy,'deadline_unchanged':verify_deadline_unchanged,'authority_file_present':verify_authority_present,'artifact_index':artifact_index,'artifact_index_sha256':sha(verify_index_raw),'restart_ack_pairs':[{ 'index':c['restart_index'],'paced_seconds':c['paced_seconds'],'pause_ack':c['pause']['ack'],'resume_ack':c['resume']['ack']} for c in chains],'expected_items':180000,'expected_verifier_output':{'schema':'faberline.aw.sift-pilot.verify-output.v1','phase':'verify','descriptor_sha256':ds,'source_commit':source,'main_image_digest':digest,'observed_items':180000,'checks':{k:'passed' for k in verify_checks},'executed':False}},'actual_main_probe':{'argv':verify_argv,'exit':verify_proc.returncode,'stdout':verify_proc.stdout,'stderr':verify_proc.stderr.strip(),'fake_provider_calls':verify_tool_log.read_text().splitlines(),'fixture_no_side_effects':verify_no_side_effects,'deadline_unchanged':verify_deadline_unchanged,'authority_file_present':verify_authority_present,'adapter_unimplemented':verify_adapter_missing,'source_line':985},'archive_controls':{'expected':['wrong gzip CRC','truncated gzip','trailing member','header/checksum/number errors','PAX/GNU/sparse/link/device','duplicate/absolute/parent traversal','declared byte/member limits','filename/hash closure','outer bytes/hash mismatch','malformed/failed/missing verifier checks','expired original deadline'],'executed':[],'counted':0,'reason':'real verify adapter is absent; baseline failed before archive parsing'}}
verify_binding_bytes=(json.dumps(verify_binding,sort_keys=True,separators=(',',':'))+'\n').encode(); verify_binding_path.write_bytes(verify_binding_bytes); verify_binding_path.chmod(0o600)
verify_report_path=pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-archive-verify-report.json')
verify_report={'schema':'faberline.aw.sift-pilot.qa-archive-verify-report.v1','assignment_sha256':'225f3ec2d8957be80710fd288716c6bb54320c0422b2d58c2a7ce1a0be2a3dc9','actual_main_exit':verify_proc.returncode,'adapter_unimplemented':verify_adapter_missing,'diagnostic':'live phase requires controller authority and is unavailable in local mode' if verify_adapter_missing else verify_proc.stderr.strip(),'archive':{'gzip_crc_ok':verify_gzip_ok,'closure_ok':verify_archive_closure,'inner_files':len(file_index),'outer_result_ok':verify_outer_result,'deadline_unchanged':verify_deadline_unchanged,'authority_present':verify_authority_present},'source_result_items':run_result.get('sent_items'),'restart_ack_pairs':len(chains),'expected_checks':len(verify_checks),'observed_checks':0,'archive_controls_expected':len(verify_binding['archive_controls']['expected']),'archive_controls_counted':0,'archive_controls_unexecuted':verify_binding['archive_controls']['expected'],'provider_calls':0,'fixture_side_effects':not verify_no_side_effects,'source_or_private_callbacks_executed':False,'cleanup_positive_still_missing':True,'check_registration_unchanged':True,'report_path':str(verify_report_path),'provider_binding_path':str(verify_binding_path),'provider_binding_sha256':sha(verify_binding_bytes),'safety_sha256':sha(pathlib.Path('/Users/chrischeng/faberlines/aw/.claude/worktrees/aw-sift-pilot-local-v1/acceptance/gcp/tests/sift_pilot_safety.sh').read_bytes()),'check_sha256':sha(pathlib.Path('/Users/chrischeng/faberlines/aw/.claude/worktrees/aw-sift-pilot-local-v1/acceptance/gcp/scripts/check.sh').read_bytes()),'failure_list':['verify adapter missing at sift-pilot-contract.py:985','archive controls uncounted until actual verify parser is reachable','cleanup positive remains missing'],'full_phase_acceptance':False}
verify_report_path.write_text(json.dumps(verify_report,sort_keys=True,separators=(',',':'))+'\n'); verify_report_path.chmod(0o600)
if verify_report_path.stat().st_size>16384 or len(verify_report_path.read_text().splitlines())>100 or stat.S_IMODE(verify_report_path.stat().st_mode)!=0o600: raise AssertionError('archive verify compact report bounds/mode invalid')
if not (verify_archive_closure and verify_outer_result and verify_deadline_unchanged and verify_authority_present and verify_positive): raise AssertionError('actual archive verify positive did not pass through the synthetic verifier')
def pack_verify_files(files):
 rows=[{'relative_path':n,'sha256':sha(v),'bytes':len(v)} for n,v in sorted(files.items())]
 manifest={'schema':'faberline.sift-pilot.evidence-manifest.v1','descriptor_sha256':ds,'source_commit':source,'main_image_digest':digest,'files':rows}
 buf=io.BytesIO()
 with gzip.GzipFile(fileobj=buf,mode='wb',filename='',mtime=0,compresslevel=1) as gz:
  with tarfile.open(fileobj=gz,mode='w',format=tarfile.USTAR_FORMAT) as tf:
   mb=json.dumps(manifest,sort_keys=True,separators=(',',':'),ensure_ascii=False,allow_nan=False).encode(); tf.addfile(ustar_header('manifest.json',len(mb)),io.BytesIO(mb))
   for n,v in sorted(files.items()): tf.addfile(ustar_header(n,len(v)),io.BytesIO(v))
 return buf.getvalue()
def checksum_header(h):
 h[148:156]=b' '*8; h[148:156]=('%06o\0 '%(sum(h))).encode(); return h
def raw_members(raw):
 out=[]; pos=0
 while pos+512<=len(raw) and raw[pos:pos+512]!=b'\0'*512:
  h=raw[pos:pos+512]; size=int(h[124:136].strip(b' \0') or b'0',8); end=pos+512+((size+511)//512)*512; out.append((pos,end,bytes(h))); pos=end
 return out
def synthetic_variant(mode):
 files=dict(synthetic_files); line=json.loads(files['source.jsonl'].splitlines()[0]); line['synthetic_verifier_case']=mode; files['source.jsonl']=(json.dumps(line,sort_keys=True,separators=(',',':'))+'\n').encode(); return pack_verify_files(files)
def write_private(path,obj): path.write_text(json.dumps(obj,sort_keys=True,separators=(',',':'))+'\n'); path.chmod(0o600)
verify_cases=[]
def run_verify_case(name,expected,packet=None,mode=None,outer=None,expired=False):
 case=T/('verify-case-'+str(len(verify_cases))); shutil.copytree(verify_root,case); cr=case/'receipts'; ca=case/'artifacts'; (cr/'pilot-verify-receipt.json').unlink(missing_ok=True); (cr/'.qa-verify-trace.jsonl').unlink(missing_ok=True)
 if packet is None: packet=synthetic_variant(mode) if mode else evidence_bytes
 ap=ca/'evidence.tar.gz'; ap.write_bytes(packet); ap.chmod(0o600)
 idx={'schema':'faberline.aw.sift-pilot.artifact-index.v1','descriptor_sha256':ds,'source_commit':source,'main_image_digest':digest,'files':[{'relative_path':'evidence.tar.gz','sha256':sha(packet),'bytes':len(packet)}]}
 if outer=='bytes': idx['files'][0]['bytes']+=1
 if outer=='hash': idx['files'][0]['sha256']='0'*64
 ir=(json.dumps(idx,sort_keys=True,separators=(',',':'))+'\n').encode(); (ca/'artifact-index.json').write_bytes(ir); (ca/'artifact-index.json').chmod(0o600)
 run=json.loads((cr/'pilot-run-receipt.json').read_text()); run['artifact_index_sha256']=sha(ir); write_private(cr/'pilot-run-receipt.json',run)
 if expired:
  dl=json.loads((cr/'pilot-deadline.json').read_text()); dl['started_monotonic_ns']=1; dl['deadline_monotonic_ns']=5400000000001; write_private(cr/'pilot-deadline.json',dl)
 argv=[str(entry_path),'verify','--descriptor',str(case/'descriptor.json'),'--receipt-dir',str(cr),'--artifact-dir',str(ca)]
 proc=subprocess.run(argv,capture_output=True,text=True,env=verify_env)
 tp=cr/'.qa-verify-trace.jsonl'; trace=[json.loads(x) for x in tp.read_text().splitlines()] if tp.is_file() else []; tp.unlink(missing_ok=True)
 passed=proc.returncode==1 and expected in proc.stderr and not (cr/'pilot-verify-receipt.json').exists() and ((mode is None and not trace) or (mode is not None and len(trace)==1 and trace[0].get('mode')==mode))
 verify_cases.append({'name':name,'expected_guard':expected,'exit':proc.returncode,'stderr':proc.stderr.strip(),'verifier_calls':len(trace),'passed':passed})
 return passed
def mutate_raw(fn):
 raw=bytearray(gzip.decompress(evidence_bytes)); fn(raw); return gzip.compress(bytes(raw),mtime=0)
raw_valid=gzip.decompress(evidence_bytes); members=raw_members(raw_valid); end_at=members[-1][1]
run_verify_case('gzip_crc','evidence gzip stream is invalid',evidence_bytes[:-8]+bytes([evidence_bytes[-8]^1])+evidence_bytes[-7:])
run_verify_case('gzip_truncated','evidence gzip is truncated or has trailing data',evidence_bytes[:-8])
run_verify_case('gzip_trailing','evidence gzip has trailing data',evidence_bytes+b'X')
run_verify_case('header_checksum','evidence tar header checksum mismatch',mutate_raw(lambda r:r.__setitem__(148,r[148]^1)))
def numeric_bad(raw):
 h=raw[:512]; h[100:108]=b'bad\0\0\0\0\0'; checksum_header(h); raw[:512]=h
run_verify_case('numeric_field','evidence tar mode is invalid',mutate_raw(numeric_bad))
for type_name,flag,link in (('pax','x',False),('gnu','g',False),('sparse','S',False),('link','1',True),('device','3',False)):
 def change_type(raw,flag=flag,link=link):
  h=raw[:512]; h[156]=ord(flag)
  if link: h[157:257]=b'target\0'+bytes(93)
  checksum_header(h); raw[:512]=h
 run_verify_case('type_'+type_name,'evidence tar regular member has a link target' if link else 'evidence tar contains unsupported member type',mutate_raw(change_type))
for path_name,value in (('duplicate',None),('absolute','/unsafe'),('parent','../unsafe')):
 def change_path(raw,path_name=path_name,value=value):
  if path_name=='duplicate':
   start,finish,_=members[0]; raw[end_at:end_at]=raw[start:finish]
  else:
   h=raw[:512]; h[:100]=bytes(100); b=value.encode(); h[:len(b)]=b; checksum_header(h); raw[:512]=h
 if path_name=='duplicate':
  duplicate_raw=bytearray(raw_valid); change_path(duplicate_raw); duplicate_packet=gzip.compress(bytes(duplicate_raw),mtime=0); duplicate_names=[x[2][:100].split(b'\0',1)[0] for x in raw_members(gzip.decompress(duplicate_packet))]; assert len(duplicate_names)==len(members)+1 and duplicate_names.count(b'manifest.json')==2; run_verify_case('path_duplicate','evidence tar has duplicate members',duplicate_packet)
 else: run_verify_case('path_'+path_name,'evidence tar path is unsafe',mutate_raw(change_path))
def size_over(raw):
 h=raw[:512]; h[124:136]=('%011o\0'%(300*1024*1024)).encode(); checksum_header(h); raw[:512]=h
run_verify_case('byte_limit','evidence tar member exceeds limit',mutate_raw(size_over))
def total_over_packet():
 out=io.BytesIO(); block=bytes(65536); member_size=256*1024*1024
 with gzip.GzipFile(fileobj=out,mode='wb',filename='',mtime=0,compresslevel=1) as gz:
  for i in range(9):
   info=tarfile.TarInfo('bounded-large-'+str(i)+'.bin'); info.size=member_size; info.mode=0o600; info.uid=0; info.gid=0; info.mtime=0
   gz.write(info.tobuf(format=tarfile.USTAR_FORMAT))
   for _ in range(member_size//len(block)): gz.write(block)
  gz.write(bytes(1024))
 return out.getvalue()
total_packet=total_over_packet(); total_expanded_bytes=9*(512+256*1024*1024)+1024
assert len(total_packet)<512*1024*1024 and total_expanded_bytes>2*1024*1024*1024 and len(total_packet)<32*1024*1024
run_verify_case('total_expanded_limit','evidence archive exceeds uncompressed limit',total_packet)
def count_over(raw):
 zeros=end_at; add=bytearray()
 for n in range(8193):
  h=bytearray(512); name=('extra/%04d'%n).encode(); h[:len(name)]=name; h[100:108]=b'0000600\0'; h[108:116]=b'0000000\0'; h[116:124]=b'0000000\0'; h[124:136]=b'00000000000\0'; h[136:148]=b'00000000000\0'; h[156]=ord('0'); h[257:263]=b'ustar\0'; h[263:265]=b'00'; checksum_header(h); add.extend(h)
 raw[zeros:zeros]=add
count_probe=bytearray(raw_valid); count_over(count_probe); assert len(raw_members(count_probe))==len(members)+8193 and len(count_probe)-len(raw_valid)==8193*512
run_verify_case('member_count','evidence tar has too many members',mutate_raw(count_over))
class LogicalOversizeBytes(bytes):
 def __len__(self): return 512*1024*1024+1
compressed_probe=LogicalOversizeBytes(); compressed_error=None
try: cost_contract._validate_evidence_archive(compressed_probe,descriptor_sha256=ds,source_commit=source,main_image_digest=digest)
except cost_contract.ContractError as exc: compressed_error=str(exc)
compressed_limit_passed=(compressed_error=='evidence archive exceeds compressed limit' and bytes.__len__(compressed_probe)==0 and len(compressed_probe)==512*1024*1024+1)
assert compressed_limit_passed
def bad_manifest(field):
 files=dict(synthetic_files); rows=[{'relative_path':n,'sha256':sha(v),'bytes':len(v)} for n,v in sorted(files.items())]
 if field=='filename': rows[0]['relative_path']='wrong.json'
 else: rows[0]['sha256']='0'*64
 manifest={'schema':'faberline.sift-pilot.evidence-manifest.v1','descriptor_sha256':ds,'source_commit':source,'main_image_digest':digest,'files':rows}; buf=io.BytesIO()
 with gzip.GzipFile(fileobj=buf,mode='wb',filename='',mtime=0,compresslevel=1) as gz:
  with tarfile.open(fileobj=gz,mode='w',format=tarfile.USTAR_FORMAT) as tf:
   mb=json.dumps(manifest,sort_keys=True,separators=(',',':')).encode(); tf.addfile(ustar_header('manifest.json',len(mb)),io.BytesIO(mb))
   for n,v in sorted(files.items()): tf.addfile(ustar_header(n,len(v)),io.BytesIO(v))
 return buf.getvalue()
run_verify_case('manifest_filename','evidence manifest file closure mismatch',bad_manifest('filename'))
run_verify_case('manifest_inner_hash','evidence member hash or size mismatch',bad_manifest('hash'))
run_verify_case('outer_bytes','artifact index closure differs',evidence_bytes,outer='bytes')
run_verify_case('outer_hash','artifact index closure differs',evidence_bytes,outer='hash')
for mode,guard in (('verifier_nonzero','local verifier did not produce a bounded result'),('verifier_missing_output','local verifier did not produce a bounded result'),('verifier_oversize','local verifier result exceeds bound'),('malformed_json','invalid JSON bytes'),('duplicate_json_key','duplicate JSON key'),('nonfinite_json','non-finite JSON'),('wrong_schema','local verifier result failed its closed checks'),('wrong_phase','local verifier result failed its closed checks'),('wrong_descriptor','local verifier result failed its closed checks'),('wrong_source','local verifier result failed its closed checks'),('wrong_image','local verifier result failed its closed checks'),('wrong_item_count','local verifier result failed its closed checks'),('checks_missing','local verifier result failed its closed checks'),('checks_extra','local verifier result failed its closed checks'),('checks_not_object','local verifier result failed its closed checks'),('check_failed','local verifier result failed its closed checks')):
 run_verify_case('verifier_'+mode,guard,mode=mode)
expiry_root=T/'verify-clock-expiry'; shutil.copytree(verify_root,expiry_root)
expiry_receipts=expiry_root/'receipts'; expiry_artifacts=expiry_root/'artifacts'; (expiry_receipts/'pilot-verify-receipt.json').unlink(missing_ok=True)
expiry_deadline_before=(expiry_receipts/'pilot-deadline.json').read_bytes(); expiry_deadline=json.loads(expiry_deadline_before)['deadline_monotonic_ns']; expiry_ticks=[expiry_deadline-1,expiry_deadline]
def expiry_clock(): return expiry_ticks.pop(0)
expiry_args=argparse.Namespace(descriptor=str(expiry_root/'descriptor.json'),receipt_dir=str(expiry_receipts),artifact_dir=str(expiry_artifacts)); expiry_error=None
expiry_before={str(x.relative_to(expiry_root)):sha(x.read_bytes()) for x in expiry_root.rglob('*') if x.is_file()}
try: cost_contract._verify_completed_run(expiry_args,clock_ns=expiry_clock)
except cost_contract.ContractError as exc: expiry_error=str(exc)
expiry_after={str(x.relative_to(expiry_root)):sha(x.read_bytes()) for x in expiry_root.rglob('*') if x.is_file()}
expiry_trace=expiry_receipts/'.qa-verify-trace.jsonl'; expiry_calls=expiry_trace.read_text().splitlines() if expiry_trace.is_file() else []; expiry_trace.unlink(missing_ok=True)
expiry_clock_passed=(expiry_error=='pilot deadline expired' and not expiry_ticks and len(expiry_before)==len(expiry_after) and expiry_before==expiry_after and (expiry_receipts/'pilot-deadline.json').read_bytes()==expiry_deadline_before and not (expiry_receipts/'pilot-verify-receipt.json').exists() and not (expiry_receipts/'.verify-input.json').exists() and not (expiry_receipts/'.verify-output.json').exists() and not expiry_calls)
verify_controls_passed=sum(x['passed'] for x in verify_cases); verify_controls_expected=len(verify_cases)
verify_group_names={'gzip':['gzip_crc','gzip_truncated','gzip_trailing'],'checksum_numeric':['header_checksum','numeric_field'],'unsupported_types':['type_pax','type_gnu','type_sparse','type_link','type_device'],'paths':['path_duplicate','path_absolute','path_parent'],'bounds':['byte_limit','member_count','total_expanded_limit'],'manifest_hash_closure':['manifest_filename','manifest_inner_hash'],'outer_closure':['outer_bytes','outer_hash'],'verifier_execution':['verifier_verifier_nonzero','verifier_verifier_missing_output','verifier_verifier_oversize'],'verifier_json':['verifier_malformed_json','verifier_duplicate_json_key','verifier_nonfinite_json'],'verifier_identity':['verifier_wrong_schema','verifier_wrong_phase','verifier_wrong_descriptor','verifier_wrong_source','verifier_wrong_image','verifier_wrong_item_count'],'verifier_checks':['verifier_checks_missing','verifier_checks_extra','verifier_checks_not_object','verifier_check_failed']}
verify_group_report={}
for group,names in verify_group_names.items():
 selected=[x for x in verify_cases if x['name'] in names]; verify_group_report[group]={'expected':len(names),'passed':sum(bool(x['passed']) for x in selected),'cases':[x['name'] for x in selected]}
verify_binding_path=pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-archive-verify-complete-provider-binding.json')
verify_binding={'schema':'faberline.aw.sift-pilot.qa-archive-verify-provider-binding.v1','assignment_sha256':'856e63441ca296e60f7f9a7249b50fbfa95014cf3ce25b28ff61ffa0abd1f9cb','actual_main_positive':{'argv':verify_argv,'exit':verify_proc.returncode,'stdout':verify_proc.stdout,'stderr':verify_proc.stderr.strip(),'verifier_calls':verify_calls,'safe_receipt':verify_success,'temps_removed':verify_temps_absent,'tool_calls':verify_tool_log.read_text().splitlines(),'passed':verify_positive},'synthetic_archive':{'gzip_crc_ok':verify_gzip_ok,'closure_ok':verify_archive_closure,'inner_file_count':len(file_index),'archive_sha256':sha(evidence_bytes),'archive_bytes':len(evidence_bytes),'outer_result_ok':verify_outer_result,'deadline_unchanged':verify_deadline_unchanged,'authority_present':verify_authority_present,'artifact_index_sha256':sha(verify_index_raw),'restart_ack_pairs':len(chains),'expected_items':180000},'archive_controls':verify_cases,'groups':verify_group_report}
verify_binding_bytes=(json.dumps(verify_binding,sort_keys=True,separators=(',',':'))+'\n').encode(); verify_binding_path.write_bytes(verify_binding_bytes); verify_binding_path.chmod(0o600)
verify_failures=[x['name']+': '+x['stderr'] for x in verify_cases if not x['passed']]
verify_report_path=pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-archive-verify-complete-report.json')
verify_report={'schema':'faberline.aw.sift-pilot.qa-archive-verify-complete-report.v1','assignment_sha256':'856e63441ca296e60f7f9a7249b50fbfa95014cf3ce25b28ff61ffa0abd1f9cb','actual_main_exit':verify_proc.returncode,'actual_main_positive_passed':verify_positive,'archive_groups_expected':11,'archive_groups':verify_group_report,'archive_controls_expected':verify_controls_expected,'archive_controls_counted':verify_controls_passed,'archive_controls_unexecuted':0 if verify_controls_expected==36 else 36-verify_controls_expected,'verifier_positive_items':verify_success.get('observed_items') if verify_success else 0,'verifier_positive_checks':verify_success.get('checks_passed') if verify_success else 0,'verifier_positive_restart_chains':verify_success.get('restart_chains') if verify_success else 0,'cleanup_positive_still_missing':True,'full_phase_acceptance':False,'failure_list':verify_failures,'provider_binding_path':str(verify_binding_path),'provider_binding_sha256':sha(verify_binding_bytes),'safety_sha256':sha(pathlib.Path('/Users/chrischeng/faberlines/aw/.claude/worktrees/aw-sift-pilot-local-v1/acceptance/gcp/tests/sift_pilot_safety.sh').read_bytes()),'check_sha256':sha(pathlib.Path('/Users/chrischeng/faberlines/aw/.claude/worktrees/aw-sift-pilot-local-v1/acceptance/gcp/scripts/check.sh').read_bytes())}
verify_report_path.write_text(json.dumps(verify_report,sort_keys=True,separators=(',',':'))+'\n'); verify_report_path.chmod(0o600)
if verify_report_path.stat().st_size>16384 or len(verify_report_path.read_text().splitlines())>100 or stat.S_IMODE(verify_report_path.stat().st_mode)!=0o600: raise AssertionError('archive verify compact report bounds/mode invalid')
if not verify_positive or verify_controls_expected!=36: raise AssertionError('archive verify mandatory controls were not all executed')
expiry_binding_path=pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-archive-expiry-causal-provider-binding.json')
expiry_binding=dict(verify_binding)
expiry_binding['assignment_sha256']='1733fb5edaebc61d25a4f09ef50296b0136c7e4b95af844fdd8d7a361af20849'
expiry_binding['expiry_clock_control']={'method':'same production function cost_contract._verify_completed_run(args, clock_ns=expiry_clock); no CLI clock patch or deadline rewrite','clock_parameter_source':'sift-pilot-contract.py:_verify_completed_run','deadline_started_monotonic_ns':json.loads(expiry_deadline_before)['started_monotonic_ns'],'deadline_monotonic_ns':expiry_deadline,'deadline_span_ns':expiry_deadline-json.loads(expiry_deadline_before)['started_monotonic_ns'],'clock_samples_ns':[expiry_deadline-1,expiry_deadline],'error':expiry_error,'clock_calls':2,'deadline_file_unchanged':(expiry_receipts/'pilot-deadline.json').read_bytes()==expiry_deadline_before,'all_state_files_unchanged':expiry_before==expiry_after,'verifier_trace_lines':len(expiry_calls),'success_receipt_written':(expiry_receipts/'pilot-verify-receipt.json').exists(),'passed':expiry_clock_passed}
expiry_binding['byte_bounds']={'compressed_bytes':{'limit':512*1024*1024,'observed_logical_length':len(compressed_probe),'allocated_bytes':bytes.__len__(compressed_probe),'method':'direct production _validate_evidence_archive bytes-like length guard','diagnostic':compressed_error,'passed':compressed_limit_passed},'member_bytes':{'limit':256*1024*1024,'declared_bytes':300*1024*1024,'method':'actual main archive fixture; header rejected before payload read','diagnostic':'evidence tar member exceeds limit','passed':next(x['passed'] for x in verify_cases if x['name']=='byte_limit')},'expanded_total_bytes':{'limit':2*1024*1024*1024,'synthetic_packet_compressed_bytes':len(total_packet),'declared_expanded_bytes':total_expanded_bytes,'method':'actual main; gzip stream emits bounded 256MiB zero members until streaming reader crosses total limit','diagnostic':'evidence archive exceeds uncompressed limit','passed':next(x['passed'] for x in verify_cases if x['name']=='total_expanded_limit')},'member_count':{'limit':8192,'base_members':len(members)-1,'synthetic_members_added':8193,'total_headers':len(members)+8193,'method':'actual main; zero-sized valid USTAR headers','diagnostic':'evidence tar has too many members','passed':next(x['passed'] for x in verify_cases if x['name']=='member_count')}}
expiry_binding_bytes=(json.dumps(expiry_binding,sort_keys=True,separators=(',',':'))+'\n').encode(); expiry_binding_path.write_bytes(expiry_binding_bytes); expiry_binding_path.chmod(0o600)
expiry_failures=[x['name']+': '+x['stderr'] for x in verify_cases if not x['passed']]
if not expiry_clock_passed: expiry_failures.append('same-function causal deadline expiry control failed: '+str(expiry_error))
expiry_report_path=pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-archive-expiry-causal-report.json')
expiry_report={'schema':'faberline.aw.sift-pilot.qa-archive-expiry-causal-report.v1','assignment_sha256':'1733fb5edaebc61d25a4f09ef50296b0136c7e4b95af844fdd8d7a361af20849','actual_main_verify_exit':verify_proc.returncode,'actual_main_verify_positive_passed':verify_positive,'archive_groups_expected':11,'archive_groups':verify_group_report,'archive_verifier_controls_expected':36,'archive_verifier_controls_counted':verify_controls_passed,'archive_verifier_controls_unexecuted':0 if verify_controls_expected==36 else 36-verify_controls_expected,'expiry_clock_control_passed':expiry_clock_passed,'expiry_method':'same production _verify_completed_run function with its declared clock_ns parameter; this is not actual CLI expiry','expiry_error':expiry_error,'expiry_verifier_calls':len(expiry_calls),'expiry_receipt_unchanged':(expiry_receipts/'pilot-deadline.json').read_bytes()==expiry_deadline_before,'size_bounds':expiry_binding['byte_bounds'],'cleanup_positive_still_missing':True,'full_phase_acceptance':False,'failure_list':expiry_failures,'provider_binding_path':str(expiry_binding_path),'provider_binding_sha256':hashlib.sha256(expiry_binding_bytes).hexdigest(),'safety_sha256':hashlib.sha256(pathlib.Path('/Users/chrischeng/faberlines/aw/.claude/worktrees/aw-sift-pilot-local-v1/acceptance/gcp/tests/sift_pilot_safety.sh').read_bytes()).hexdigest(),'check_sha256':hashlib.sha256(pathlib.Path('/Users/chrischeng/faberlines/aw/.claude/worktrees/aw-sift-pilot-local-v1/acceptance/gcp/scripts/check.sh').read_bytes()).hexdigest()}
expiry_report_path.write_text(json.dumps(expiry_report,sort_keys=True,separators=(',',':'))+'\n'); expiry_report_path.chmod(0o600)
if expiry_report_path.stat().st_size>16384 or len(expiry_report_path.read_text().splitlines())>100 or stat.S_IMODE(expiry_report_path.stat().st_mode)!=0o600: raise AssertionError('causal archive expiry compact report bounds/mode invalid')
if not (expiry_clock_passed and compressed_limit_passed): raise AssertionError('causal expiry or compressed-byte bounds control failed')
print('real run CLI exit:',proc.returncode,'provider reads:',len(calls),'restart transitions:',len(transitions));print('source runner events:',json.dumps([x.get('event') for x in source_events],separators=(',',':')));print('source handoff positive:',runtime_positive,'source request overwrites:',len(host_request_overwrites),'matched source ACKs:',source_report['matched_source_acks']);print('readiness variant exit:',phase_proc.returncode,'helper calls:',len(phase_callbacks),'ACK writes:',len(phase_ack_writes),'Pod snapshots:',len(phase_pods));print('terminal receipts:',len(terminal_receipts))
print('runtime image cases:',json.dumps([{'name':x['name'],'exit':x['actual_exit'],'passed':x['case_passed'],'expected':x['expected']} for x in runtime_image_positive_results],separators=(',',':')));print('runtime controls counted:',report['runtime_controls_counted'],'report:',runtime_report_path)
print('verify actual main exit:',verify_proc.returncode,'adapter missing:',verify_adapter_missing,'archive controls counted:',verify_controls_passed,'expected:',verify_controls_expected,'report:',verify_report_path)
cleanup_root=verify_root; cleanup_receipts=verify_receipts; cleanup_artifacts=verify_artifacts
cleanup_descriptor=verify_descriptor; cleanup_d=json.loads(cleanup_descriptor.read_text())
cleanup_auth_path=cleanup_receipts/'controller-runtime-authorization.json'; cleanup_deadline_path=cleanup_receipts/'pilot-deadline.json'
cleanup_auth=json.loads(cleanup_auth_path.read_text()); cleanup_deadline_raw=cleanup_deadline_path.read_bytes()
namespace_name=cleanup_auth['namespace']['name']; cleanup_acq=cleanup_auth['namespace']['acquisition_id']
assert cleanup_d==D and cleanup_auth_path.read_bytes()==(rec/'controller-runtime-authorization.json').read_bytes()
assert cleanup_deadline_raw==(rec/'pilot-deadline.json').read_bytes()
assert verify_positive and cost_first_passed and cost_retry_passed and runtime_positive
assert main_handshake['actual_cli_first_observation']['exit']==1 and main_handshake['actual_cli_bound_retry']['exit']==0
assert main_handshake['actual_cli_bound_retry']['same_deadline_file_identity'] and main_handshake['actual_cli_bound_retry']['same_deadline_values']
assert main_handshake['actual_cli_first_observation']['receipt_binding'] and main_handshake['actual_cli_bound_retry']['deadline']==main_handshake['actual_cli_first_observation']['deadline']
cleanup_run_receipt=json.loads((cleanup_receipts/'pilot-run-receipt.json').read_text())
assert cleanup_run_receipt==safe_run_receipt and cleanup_run_receipt['namespace_uid']==uid
cleanup_verify_receipt=verify_success_path.read_bytes(); assert verify_positive and json.loads(cleanup_verify_receipt)['production_accepted'] is False
cleanup_shared_files=['descriptor.sha256','render.sha256','render-output.json','controller-cost-inputs.json','cost-observation.json','pilot-run-receipt.json']
for safe_name in cleanup_shared_files:
 source_safe=rec/safe_name; target_safe=cleanup_receipts/safe_name
 if source_safe.is_file():
  if target_safe.is_file(): assert target_safe.read_bytes()==source_safe.read_bytes()
  else: target_safe.write_bytes(source_safe.read_bytes()); target_safe.chmod(0o600)
for safe_name in cleanup_shared_files+['controller-runtime-authorization.json','pilot-deadline.json']:
 target_safe=cleanup_receipts/safe_name
 if target_safe.is_file(): target_safe.chmod(0o600)
cleanup_receipts.chmod(0o700); cleanup_artifacts.chmod(0o700)
cleanup_ownership_root=cleanup_receipts/'kubernetes-ownership'; cleanup_ownership_root.mkdir(mode=0o700,exist_ok=True)
source_ownership_root=rec/'kubernetes-ownership'
for leaf in (f'namespace-{namespace_name}.manifest.json',f'namespace-{namespace_name}.intent.json',f'namespace-{namespace_name}.json'):
 source_owned=source_ownership_root/leaf; target_owned=cleanup_ownership_root/leaf
 assert source_owned.is_file() and not source_owned.is_symlink()
 if source_owned.resolve()!=target_owned.resolve(): target_owned.write_bytes(source_owned.read_bytes()); target_owned.chmod(0o600)
ns_manifest=cleanup_ownership_root/f'namespace-{namespace_name}.manifest.json'; ns_intent=cleanup_ownership_root/f'namespace-{namespace_name}.intent.json'; ns_receipt=cleanup_ownership_root/f'namespace-{namespace_name}.json'
ns_receipt_value=json.loads(ns_receipt.read_text()); assert ns_receipt_value['uid']==cleanup_run_receipt['namespace_uid'] and ns_receipt_value['acceptance_acquisition_id']==cleanup_acq
labels=namespace_fixture['metadata']['labels']; namespace=namespace_fixture
cleanup_live_namespace=json.loads(json.dumps(namespace))
cleanup_live_namespace['metadata']['labels']={**labels,'kubernetes.io/metadata.name':namespace_name}
cleanup_namespace_path=state/'namespace.json'; cleanup_namespace_path.write_text(json.dumps(cleanup_live_namespace,sort_keys=True,separators=(',',':'))+'\n'); cleanup_namespace_path.chmod(0o600)
assert namespace['metadata']['name']==namespace_name and namespace['metadata']['uid']==cleanup_run_receipt['namespace_uid'] and labels==owner_labels
cleanup_dstate=json.loads(cleanup_deadline_raw)
cleanup_deadline_before={'raw_sha256':sha(cleanup_deadline_raw),'started_monotonic_ns':cleanup_dstate['started_monotonic_ns'],'deadline_monotonic_ns':cleanup_dstate['deadline_monotonic_ns'],'span_ns':cleanup_dstate['deadline_monotonic_ns']-cleanup_dstate['started_monotonic_ns']}
cleanup_auth_sha=sha(cleanup_auth_path.read_bytes()); cleanup_descriptor_sha=sha(cleanup_descriptor.read_bytes())
cleanup_fixture=T/'synthetic-owned-state'; cleanup_fixture.mkdir(mode=0o700)
cleanup_registry={'main_tag':cleanup_d['image']['unique_tag'],'main_image':cleanup_d['image']['repository']+'@'+cleanup_d['image']['digest'],'tags':[{'tag':cleanup_d['image']['unique_tag'],'image':cleanup_d['image']['repository']+'@'+cleanup_d['image']['digest'],'version':'projects/axiom-502607/locations/asia-east1/repositories/courier/packages/sift-pilot-a605ae3-20261003/versions/sha256:'+cleanup_d['image']['digest'].split(':',1)[1]}]}
registry_fixture=cleanup_fixture/'registry-tags.json'; registry_fixture.write_text(json.dumps(cleanup_registry,sort_keys=True,separators=(',',':'))+'\n'); registry_fixture.chmod(0o600)
cleanup_package='projects/axiom-502607/locations/asia-east1/repositories/courier/packages/sift-pilot-a605ae3-20261003'
cleanup_package_name=cleanup_package.rsplit('/',1)[1]
cleanup_tags=[{'tag':cleanup_package+'/tags/'+cleanup_d['image']['unique_tag'],'image':cleanup_d['image']['repository'],'version':cleanup_package+'/versions/'+cleanup_d['image']['digest'].replace(':','%3A')}]
cleanup_versions=[{'name':cleanup_package+'/versions/'+cleanup_d['image']['digest'],'description':'synthetic approved image version','createTime':'2026-10-04T00:00:00Z','updateTime':'2026-10-04T00:00:00Z','relatedTags':[cleanup_package+'/tags/'+cleanup_d['image']['unique_tag']],'metadata':{'synthetic':'true'},'annotations':{'qa':'synthetic'}}]
cleanup_responses=runroot/'cleanup-responses'; cleanup_responses.mkdir(mode=0o700,exist_ok=True)
def add_cleanup_response(argv,value,name):
 response_path=cleanup_responses/name; response_path.write_text(json.dumps(value,sort_keys=True,separators=(',',':'))+'\n'); response_path.chmod(0o600)
 rows=json.loads(config.read_text()); rows=[x for x in rows if x['argv']!=argv]; rows.append({'argv':argv,'response':str(response_path)}); config.write_text(json.dumps(rows,separators=(',',':')))
cleanup_repo=cleanup_d['image']['repository']; cleanup_tag=cleanup_d['image']['unique_tag']; cleanup_digest=cleanup_d['image']['digest']
add_cleanup_response(['gcloud','artifacts','docker','images','describe',cleanup_repo+':'+cleanup_tag,'--project=axiom-502607','--format=json'],{'image_summary':{'digest':cleanup_digest,'fully_qualified_digest':cleanup_repo+'@'+cleanup_digest}},'describe.json')
add_cleanup_response(['gcloud','artifacts','docker','tags','list',cleanup_repo,'--project=axiom-502607','--format=json'],cleanup_tags,'tags.json')
add_cleanup_response(['gcloud','artifacts','versions','list','--package=sift-pilot-a605ae3-20261003','--repository=courier','--location=asia-east1','--project=axiom-502607','--format=json'],cleanup_versions,'versions.json')
add_cleanup_response(['kubectl','get','namespace',namespace_name,'-o','json'],cleanup_live_namespace,'namespace.json')
cleanup_transport_state=T/'cleanup-transport-state'; cleanup_transport_state.mkdir(mode=0o700,exist_ok=True)
cleanup_transport_trace=T/'cleanup-provider-calls.jsonl'; cleanup_transport_trace.write_text('')
cleanup_other_digest='sha256:'+'a'*64
cleanup_base_tags=cleanup_tags+[{'tag':cleanup_package+'/tags/synthetic-retained-tag','image':cleanup_repo,'version':cleanup_package+'/versions/'+cleanup_other_digest}]
cleanup_base_versions=cleanup_versions+[{'name':cleanup_package+'/versions/'+cleanup_other_digest,'description':'synthetic unrelated retained version','createTime':'2026-10-03T00:00:00Z','updateTime':'2026-10-03T00:00:00Z','relatedTags':[cleanup_package+'/tags/synthetic-retained-tag'],'metadata':{'synthetic':'retained'},'annotations':{'qa':'preserve'}}]
cleanup_fake=r'''#!/usr/bin/env python3
import hashlib,json,os,pathlib,re,sys
name=pathlib.Path(sys.argv[0]).name; argv=[name,*sys.argv[1:]]; root=pathlib.Path(os.environ['RUN_CLEANUP_STATE']); trace=pathlib.Path(os.environ['RUN_CLEANUP_TRACE']); mode=os.environ.get('RUN_CLEANUP_VARIANT','positive'); ns=os.environ['RUN_CLEANUP_NAMESPACE']; repo=os.environ['RUN_CLEANUP_REPO']; tag=os.environ['RUN_CLEANUP_TAG']; digest=os.environ['RUN_CLEANUP_DIGEST']; package=os.environ['RUN_CLEANUP_PACKAGE']; pkgname=os.environ['RUN_CLEANUP_PACKAGE_NAME']
def emit(v): return (json.dumps(v,sort_keys=True,separators=(',',':'))+'\n').encode()
def getj(n): return json.loads((root/n).read_text())
def putj(n,v): p=root/n; p.write_bytes(emit(v)); p.chmod(0o600)
def done(code,out=b'',err=b'',payload=b'',effect=None):
 row={'argv':argv,'exit':code,'stdout_sha256':hashlib.sha256(out).hexdigest(),'stderr':err.decode('utf-8','replace'),'stdin_json':None,'matched':True,'effect':effect}
 if out:
  try: row['stdout_json']=json.loads(out)
  except Exception: row['stdout_json']=None
 if payload:
  try: row['stdin_json']=json.loads(payload)
  except Exception: row['stdin_json']={'parse_error':True}
 with trace.open('a') as f:f.write(json.dumps(row,sort_keys=True,separators=(',',':'))+'\n')
 if out:sys.stdout.buffer.write(out)
 if err:sys.stderr.buffer.write(err)
 raise SystemExit(code)
def missing(): done(1,b'',('Error from server (NotFound): namespaces "'+ns+'" not found\n').encode())
if name=='kubectl':
 if argv==['kubectl','get','namespace',ns,'-o','json']:
  if mode=='namespace_read_failure': done(1,b'',b'synthetic API timeout\n')
  if (root/'absent').exists(): missing()
  obj=getj('namespace.json')
  done(0,emit(obj))
 if len(argv)==5 and argv[:2]==['kubectl','delete'] and argv[2]=='--raw=/api/v1/namespaces/'+ns and argv[3:]==['-f','-']:
  payload=sys.stdin.buffer.read()
  try: opts=json.loads(payload)
  except Exception: done(1,b'',b'invalid DeleteOptions JSON\n',payload,{'deleted':False})
  obj=getj('namespace.json'); expected={'apiVersion':'v1','kind':'DeleteOptions','propagationPolicy':'Foreground','preconditions':{'uid':obj['metadata']['uid'],'resourceVersion':obj['metadata']['resourceVersion']}}
  if opts!=expected: done(1,b'',b'DeleteOptions UID/resourceVersion precondition mismatch\n',payload,{'deleted':False,'expected':expected})
  putj('delete-options.json',opts); (root/'absent').write_text('1')
  done(0,payload=payload,effect={'deleted':True,'uid':opts['preconditions']['uid'],'resourceVersion':opts['preconditions']['resourceVersion']})
 if len(argv)==5 and argv[:2]==['kubectl','wait'] and argv[2]=='--for=delete' and argv[3]=='namespace/'+ns and re.fullmatch(r'--timeout=[1-9][0-9]*s',argv[4]):
  if not (root/'absent').exists(): done(1,b'',b'namespace still present\n')
  if mode=='namespace_recreated_after_delete':
   obj=getj('namespace.json'); obj['metadata']['uid']='synthetic-recreated-after-delete'; obj['metadata']['resourceVersion']='999'; putj('namespace.json',obj); (root/'absent').unlink()
  done(0)
 row={'argv':argv,'exit':97,'stdout_sha256':hashlib.sha256(b'').hexdigest(),'stderr':'unlisted synthetic kubectl argv: '+repr(argv),'matched':False}
 with trace.open('a') as f:f.write(json.dumps(row,sort_keys=True,separators=(',',':'))+'\n')
 sys.stderr.write(row['stderr']+'\n'); raise SystemExit(97)
if name=='gcloud':
 state=getj('registry.json')
 if argv==['gcloud','artifacts','docker','images','describe',repo+':'+tag,'--project=axiom-502607','--format=json']:
  value=digest if mode!='wrong_main_digest' else 'sha256:'+'0'*64
  done(0,emit({'image_summary':{'digest':value,'fully_qualified_digest':repo+'@'+value}}))
 if argv==['gcloud','artifacts','docker','tags','list',repo,'--project=axiom-502607','--format=json']:
  count=int((root/'tags-list-count').read_text())+1 if (root/'tags-list-count').exists() else 1; (root/'tags-list-count').write_text(str(count))
  if mode=='tag_swap_after_namespace_wait' and count==2:
   for row in state['tags']:
    if row['tag']==package+'/tags/'+tag: row['version']=package+'/versions/'+os.environ['RUN_CLEANUP_OTHER_DIGEST']
   putj('registry.json',state)
  if mode in ('shared_index_after_namespace_wait','shared_index_after_tag_delete') and count==(2 if mode=='shared_index_after_namespace_wait' else 3):
   state['tags'].append({'tag':package+'/tags/synthetic-shared-tag','image':repo,'version':package+'/versions/'+digest.replace(':','%3A')}); putj('registry.json',state)
  if mode=='wrong_main_tag' and count==1:
   for row in state['tags']:
    if row['tag']==package+'/tags/'+tag: row['tag']=package+'/tags/synthetic-wrong-tag'
   putj('registry.json',state)
  if mode=='shared_index_initial' and count==1:
   state['tags'].append({'tag':package+'/tags/synthetic-shared-tag','image':repo,'version':package+'/versions/'+digest.replace(':','%3A')}); putj('registry.json',state)
  if mode=='final_tag_still_present' and count==4:
   state['tags'].append({'tag':package+'/tags/'+tag,'image':repo,'version':package+'/versions/'+digest.replace(':','%3A')}); putj('registry.json',state)
  if mode=='final_tags_read_failure' and count==4: done(1,b'',b'synthetic final tag inventory timeout\n')
  if mode=='malformed_tags': done(0,b'{"partial":')
  done(0,emit(state['tags']))
 if argv==['gcloud','artifacts','versions','list','--package='+pkgname,'--repository=courier','--location=asia-east1','--project=axiom-502607','--format=json']:
  count=int((root/'versions-list-count').read_text())+1 if (root/'versions-list-count').exists() else 1; (root/'versions-list-count').write_text(str(count))
  if mode=='missing_registry_evidence': done(1,b'',b'synthetic inventory unavailable\n')
  if mode=='malformed_versions': done(0,emit([{'name':'unknown/versions/nope'}]))
  if mode=='final_versions_read_failure' and count==4: done(1,b'',b'synthetic final version inventory timeout\n')
  if mode=='final_version_still_present' and count==4:
   state['versions'].append({'name':package+'/versions/'+digest,'description':'synthetic approved image version','createTime':'2026-10-03T00:00:00Z','updateTime':'2026-10-03T00:00:00Z','relatedTags':[package+'/tags/'+tag],'metadata':{'synthetic':'approved'},'annotations':{'qa':'presence-control'}}); putj('registry.json',state)
  done(0,emit(state['versions']))
 if argv==['gcloud','artifacts','docker','tags','delete',repo+':'+tag,'--project=axiom-502607','--quiet']:
  if mode=='tag_delete_nonzero': done(1,b'',b'synthetic registry tag delete rejected\n',effect={'deleted':False,'uncertain':False})
  before=len(state['tags']); state['tags']=[x for x in state['tags'] if x['tag']!=package+'/tags/'+tag]
  if len(state['tags'])==before: done(1,b'',b'exact tag absent\n',effect={'deleted':False})
  putj('registry.json',state)
  if mode=='tag_delete_uncertain': done(1,b'',b'synthetic registry tag delete response uncertain\n',effect={'deleted_tag':package+'/tags/'+tag,'uncertain':True})
  done(0,effect={'deleted_tag':package+'/tags/'+tag})
 if argv==['gcloud','artifacts','docker','images','delete',repo+'@'+digest,'--project=axiom-502607','--quiet']:
  target=package+'/versions/'+digest.replace(':','%3A')
  if any(x['version'] in (target,target.replace('%3A',':')) for x in state['tags']): done(1,b'',b'non-forced digest remains tagged\n',effect={'deleted':False})
  if mode=='index_delete_nonzero': done(1,b'',b'synthetic registry index delete rejected\n',effect={'deleted':False,'uncertain':False})
  state['versions']=[x for x in state['versions'] if x.get('name') not in (target,target.replace('%3A',':'))]
  putj('registry.json',state)
  if mode=='index_delete_uncertain': done(1,b'',b'synthetic registry index delete response uncertain\n',effect={'deleted_version':target,'uncertain':True})
  done(0,effect={'deleted_version':target})
 row={'argv':argv,'exit':97,'stdout_sha256':hashlib.sha256(b'').hexdigest(),'stderr':'unlisted synthetic gcloud argv: '+repr(argv),'matched':False}
 with trace.open('a') as f:f.write(json.dumps(row,sort_keys=True,separators=(',',':'))+'\n')
 sys.stderr.write(row['stderr']+'\n'); raise SystemExit(97)
raise SystemExit(97)
'''
cleanup_bin=T/'cleanup-bin'; cleanup_bin.mkdir(mode=0o700,exist_ok=True)
for cleanup_name in ('kubectl','gcloud'):
 cleanup_exe=cleanup_bin/cleanup_name; cleanup_exe.write_text(cleanup_fake); cleanup_exe.chmod(0o700); compile(cleanup_fake,str(cleanup_exe),'exec')
ns_manifest_bytes=ns_manifest.read_bytes(); ns_intent_value=json.loads(ns_intent.read_text())
assert hashlib.sha256(ns_manifest_bytes).hexdigest()==ns_intent_value['manifest_sha256'] and ns_receipt_value['uid']==namespace['metadata']['uid']
assert ns_intent_value['acceptance_acquisition_id']==cleanup_acq and len(labels)==4
assert cleanup_live_namespace['metadata']['labels']=={**owner_labels,'kubernetes.io/metadata.name':namespace_name}
assert cleanup_tags==[{'tag':cleanup_package+'/tags/'+cleanup_tag,'image':cleanup_repo,'version':cleanup_package+'/versions/'+cleanup_digest.replace(':','%3A')}]
helper_path=pathlib.Path(entry_path).with_name('kubernetes-ownership.sh'); ownership_argv=['/bin/bash','-c','source "$1" && delete_owned_kubernetes_resource "$2" "$3" "$4" "$5" "$6" "$7" "$8"','aw-sift-pilot',str(helper_path),'namespace',namespace_name,str(cleanup_ownership_root),'axiom-502607',cleanup_d['run_id'],cleanup_acq,'300']
namespace_transport={'mode':'finite_conditional_fake_only','unlisted_argv_exit':97,'get_live_argv':['kubectl','get','namespace',namespace_name,'-o','json'],'get_live_response':cleanup_live_namespace,'delete_argv':['kubectl','delete','--raw=/api/v1/namespaces/'+namespace_name,'-f','-'],'delete_stdin_predicate':{'apiVersion':'v1','kind':'DeleteOptions','propagationPolicy':'Foreground','preconditions':{'uid':namespace['metadata']['uid'],'resourceVersion':namespace['metadata']['resourceVersion']}},'delete_effect':'transition only this synthetic exact namespace to absent after the stdin predicate matches','wait_argv':['kubectl','wait','--for=delete','namespace/'+namespace_name,'--timeout=300s'],'final_get_argv':['kubectl','get','namespace',namespace_name,'-o','json'],'final_get_response':{'exit':1,'stderr':'Error from server (NotFound): namespaces "'+namespace_name+'" not found'},'helper_argv':ownership_argv,'only_mutable_target':'exact approved namespace name with matching UID, four labels, receipt and intent'}
registry_transport={'mode':'finite_conditional_fake_only','unlisted_argv_exit':97,'tags_list_argv':['gcloud','artifacts','docker','tags','list',cleanup_d['image']['repository'],'--project=axiom-502607','--format=json'],'tags_list_response':cleanup_tags,'versions_list_argv':['gcloud','artifacts','versions','list','--package=sift-pilot-a605ae3-20261003','--repository=courier','--location=asia-east1','--project=axiom-502607','--format=json'],'versions_list_response':cleanup_versions,'image_describe_argv':['gcloud','artifacts','docker','images','describe',cleanup_d['image']['repository']+':'+cleanup_d['image']['unique_tag'],'--project=axiom-502607','--format=json'],'image_describe_response':{'image_summary':{'digest':cleanup_d['image']['digest'],'fully_qualified_digest':cleanup_d['image']['repository']+'@'+cleanup_d['image']['digest']}},'full_inventory_required':True,'delete_command':'not invoked until the genuine same-stage positive passes','never_delete':['auxiliary image','node','PVC','pool','cluster','IAM','other namespace']}
cleanup_argv=[str(entry_path),'cleanup','--descriptor',str(cleanup_descriptor),'--receipt-dir',str(cleanup_receipts),'--artifact-dir',str(cleanup_artifacts)]
assert all(type(x) is str for x in cleanup_argv) and cleanup_argv[0]==str(entry_path) and cleanup_argv[2:]==['--descriptor',str(cleanup_descriptor),'--receipt-dir',str(cleanup_receipts),'--artifact-dir',str(cleanup_artifacts)]
cleanup_state_paths=[cleanup_descriptor,cleanup_auth_path,cleanup_deadline_path,cleanup_receipts/'descriptor.sha256',cleanup_receipts/'render.sha256',cleanup_receipts/'render-output.json',cleanup_receipts/'controller-cost-inputs.json',cleanup_receipts/'cost-observation.json',cleanup_receipts/'pilot-run-receipt.json',cleanup_receipts/'pilot-verify-receipt.json',ns_manifest,ns_intent,ns_receipt,verify_artifacts/'artifact-index.json',verify_archive]
cleanup_required_0600=[cleanup_auth_path,cleanup_deadline_path,cleanup_receipts/'render-output.json',cleanup_receipts/'controller-cost-inputs.json',cleanup_receipts/'cost-observation.json',ns_manifest,ns_intent,ns_receipt]
cleanup_mode_owner_sizes=[{'path':p.name,'mode':stat.S_IMODE(p.stat().st_mode),'uid':p.stat().st_uid,'size':p.stat().st_size,'valid':p.is_file() and not p.is_symlink() and stat.S_IMODE(p.stat().st_mode)==0o600 and p.stat().st_uid==os.getuid() and p.stat().st_size<=262144} for p in cleanup_required_0600]
for p in (cleanup_transport_state/'namespace.json',cleanup_transport_state/'registry.json'):
 p.unlink(missing_ok=True)
cleanup_transport_state.joinpath('namespace.json').write_text(json.dumps(cleanup_live_namespace,sort_keys=True,separators=(',',':'))+'\n'); cleanup_transport_state.joinpath('namespace.json').chmod(0o600)
cleanup_transport_state.joinpath('registry.json').write_text(json.dumps({'tags':cleanup_base_tags,'versions':cleanup_base_versions},sort_keys=True,separators=(',',':'))+'\n'); cleanup_transport_state.joinpath('registry.json').chmod(0o600)
cleanup_transport_trace.write_text('')
cleanup_env=verify_env.copy(); cleanup_env['PATH']=str(cleanup_bin)+os.pathsep+verify_env['PATH']; cleanup_env.update({'RUN_CLEANUP_STATE':str(cleanup_transport_state),'RUN_CLEANUP_TRACE':str(cleanup_transport_trace),'RUN_CLEANUP_VARIANT':'positive','RUN_CLEANUP_NAMESPACE':namespace_name,'RUN_CLEANUP_REPO':cleanup_repo,'RUN_CLEANUP_TAG':cleanup_tag,'RUN_CLEANUP_DIGEST':cleanup_digest,'RUN_CLEANUP_PACKAGE':cleanup_package,'RUN_CLEANUP_PACKAGE_NAME':cleanup_package_name,'RUN_CLEANUP_OTHER_DIGEST':cleanup_other_digest})
cleanup_case_specs=[
 {'name':'namespace_uid_swap','guard':'cleanup namespace ownership receipt differs','mutation':'uid'},
 *[{'name':'ownership_label_'+str(i+1),'guard':'cleanup namespace live ownership differs','mutation':'label:'+k} for i,k in enumerate(labels)],
 {'name':'namespace_recreated_after_delete','guard':'owned namespace deletion helper failed','variant':'namespace_recreated_after_delete'},
 {'name':'unknown_namespace_absence','guard':'cleanup namespace live ownership is unavailable','mutation':'absent'},
 {'name':'namespace_read_failure','guard':'cleanup namespace live ownership is unavailable','variant':'namespace_read_failure'},
 {'name':'invalid_ownership_receipt','guard':'cleanup namespace ownership receipt differs','mutation':'ownership_uid'},
 {'name':'missing_ownership_receipt','guard':'authority or cost file must be regular','mutation':'remove_ownership'},
 {'name':'uncertain_intent_matching_manifest','guard':'exit 0','mutation':'intent_v2_valid'},
 {'name':'uncertain_intent_manifest_mismatch','guard':'cleanup namespace intent manifest differs','mutation':'intent_v2_bad'},
 {'name':'wrong_main_tag','guard':'cleanup tag/index inventory presence differs','variant':'wrong_main_tag'},
 {'name':'wrong_main_digest','guard':'cleanup approved registry index differs','variant':'wrong_main_digest'},
 {'name':'shared_digest_tag','guard':'cleanup tag/index inventory presence differs','variant':'shared_index_initial'},
 {'name':'truncated_tag_inventory','guard':'cleanup inventory JSON is invalid','variant':'malformed_tags'},
 {'name':'unknown_version_inventory','guard':'cleanup version inventory parent differs','variant':'malformed_versions'},
 {'name':'missing_registry_evidence','guard':'cleanup inventory read failed: gcloud','variant':'missing_registry_evidence'},
 {'name':'original_deadline_bounded_grace','guard':'injected_clock_exit_0','clock':'grace'},
 {'name':'expired_cleanup_grace','guard':'cleanup-only grace expired','clock':'expired'},
 {'name':'cleanup_without_run_receipt','guard':'exit 0','mutation':'remove_run'},
 {'name':'cleanup_without_verify_receipt','guard':'exit 0','mutation':'remove_verify'},
 {'name':'terminal_cleanup_receipt','guard':'cleanup receipt already exists','mutation':'terminal'},
 {'name':'tag_swap_after_namespace_wait','guard':'approved tag/index association differs','variant':'tag_swap_after_namespace_wait'},
 {'name':'shared_index_after_namespace_wait','guard':'cleanup tag/index inventory presence differs','variant':'shared_index_after_namespace_wait'},
 {'name':'shared_index_after_tag_delete','guard':'cleanup tag/index inventory presence differs','variant':'shared_index_after_tag_delete'},
]
cleanup_case_base=T/'cleanup-control-cases'; cleanup_case_base.mkdir(mode=0o700,exist_ok=True)
cleanup_case_fixtures={}
def _write_case_json(path,value): path.write_text(json.dumps(value,sort_keys=True,separators=(',',':'))+'\n'); path.chmod(0o600)
for spec in cleanup_case_specs:
 case_root=cleanup_case_base/spec['name']; case_receipts=case_root/'receipts'; case_artifacts=case_root/'artifacts'; case_state=case_root/'state'
 shutil.copytree(cleanup_receipts,case_receipts); shutil.copytree(cleanup_artifacts,case_artifacts); case_state.mkdir(mode=0o700)
 for directory,dirs,files in os.walk(case_receipts):
  pathlib.Path(directory).chmod(0o700)
  for leaf in files:
   fp=pathlib.Path(directory)/leaf
   if fp.is_file() and not fp.is_symlink(): fp.chmod(0o600)
 for directory,dirs,files in os.walk(case_artifacts):
  pathlib.Path(directory).chmod(0o700)
  for leaf in files:
   fp=pathlib.Path(directory)/leaf
   if fp.is_file() and not fp.is_symlink(): fp.chmod(0o600)
 _write_case_json(case_state/'namespace.json',cleanup_live_namespace)
 _write_case_json(case_state/'registry.json',{'tags':cleanup_base_tags,'versions':cleanup_base_versions})
 mutation=spec.get('mutation'); ownfile=case_receipts/'kubernetes-ownership'/('namespace-'+namespace_name+'.json'); intentfile=case_receipts/'kubernetes-ownership'/('namespace-'+namespace_name+'.intent.json'); manifestfile=case_receipts/'kubernetes-ownership'/('namespace-'+namespace_name+'.manifest.json')
 if mutation=='uid':
  obj=json.loads((case_state/'namespace.json').read_text()); obj['metadata']['uid']='synthetic-wrong-uid'; _write_case_json(case_state/'namespace.json',obj)
 elif mutation and mutation.startswith('label:'):
  obj=json.loads((case_state/'namespace.json').read_text()); obj['metadata']['labels'][mutation.split(':',1)[1]]='synthetic-wrong-label'; _write_case_json(case_state/'namespace.json',obj)
 elif mutation=='absent': (case_state/'absent').write_text('1')
 elif mutation=='ownership_uid':
  obj=json.loads(ownfile.read_text()); obj['uid']='synthetic-wrong-uid'; _write_case_json(ownfile,obj)
 elif mutation=='remove_ownership': ownfile.unlink()
 elif mutation in ('intent_v2_valid','intent_v2_bad'):
  mhash=hashlib.sha256(manifestfile.read_bytes()).hexdigest()
  intent={'schema':'axiom.gcp.kubernetes-ownership-intent.v2','resource_type':'namespace','api_version':'v1','kind':'Namespace','name':namespace_name,'project_id':'axiom-502607','run_id':cleanup_d['run_id'],'acceptance_acquisition_id':cleanup_acq,'manifest_sha256':mhash if mutation=='intent_v2_valid' else '0'*64,'request_deadline_unix':1893456000}
  _write_case_json(intentfile,intent)
 elif mutation=='remove_run': (case_receipts/'pilot-run-receipt.json').unlink()
 elif mutation=='remove_verify': (case_receipts/'pilot-verify-receipt.json').unlink()
 elif mutation=='terminal': _write_case_json(case_receipts/'pilot-cleanup-receipt.json',{'schema':'faberline.aw.sift-pilot.cleanup-receipt.v1','synthetic_terminal':True})
 cleanup_case_fixtures[spec['name']]={'root':case_root,'receipts':case_receipts,'artifacts':case_artifacts,'state':case_state,'trace':case_root/'calls.jsonl','spec':spec}
 assert (case_receipts/'controller-runtime-authorization.json').read_bytes()==cleanup_auth_path.read_bytes()
 assert (case_receipts/'pilot-deadline.json').read_bytes()==cleanup_deadline_raw
 assert all(type(x) is str for x in cleanup_argv)
 for needed in (case_receipts/'controller-runtime-authorization.json',case_receipts/'pilot-deadline.json',intentfile,manifestfile): assert needed.is_file() and not needed.is_symlink() and stat.S_IMODE(needed.stat().st_mode)==0o600
assert len(cleanup_case_fixtures)==len(cleanup_case_specs)==26
cleanup_failure_specs=[
 {'name':'tag_delete_nonzero','variant':'tag_delete_nonzero','guard':'approved main image tag deletion failed','delete':'tag','effect':'unchanged'},
 {'name':'tag_delete_uncertain','variant':'tag_delete_uncertain','guard':'approved main image tag deletion failed','delete':'tag','effect':'applied_uncertain'},
 {'name':'index_delete_nonzero','variant':'index_delete_nonzero','guard':'approved main image index deletion failed','delete':'index','effect':'unchanged'},
 {'name':'index_delete_uncertain','variant':'index_delete_uncertain','guard':'approved main image index deletion failed','delete':'index','effect':'applied_uncertain'},
 {'name':'final_tags_read_failure','variant':'final_tags_read_failure','guard':'cleanup inventory read failed: gcloud','delete':'final_tags','effect':'read_failed'},
 {'name':'final_versions_read_failure','variant':'final_versions_read_failure','guard':'cleanup inventory read failed: gcloud','delete':'final_versions','effect':'read_failed'},
 {'name':'final_tag_still_present','variant':'final_tag_still_present','guard':'cleanup tag/index inventory presence differs','delete':'final_tag','effect':'present'},
 {'name':'final_version_still_present','variant':'final_version_still_present','guard':'cleanup version inventory presence differs','delete':'final_version','effect':'present'},
]
cleanup_failure_base=T/'cleanup-failure-proof-cases'; shutil.rmtree(cleanup_failure_base,ignore_errors=True); cleanup_failure_base.mkdir(mode=0o700)
cleanup_failure_fixtures={}
for spec in cleanup_failure_specs:
 case_root=cleanup_failure_base/spec['name']; case_receipts=case_root/'receipts'; case_artifacts=case_root/'artifacts'; case_state=case_root/'state'
 shutil.copytree(cleanup_receipts,case_receipts); shutil.copytree(cleanup_artifacts,case_artifacts); case_state.mkdir(mode=0o700)
 for top in (case_receipts,case_artifacts):
  for directory,dirs,files in os.walk(top):
   pathlib.Path(directory).chmod(0o700)
   for leaf in files:
    fp=pathlib.Path(directory)/leaf
    if fp.is_file() and not fp.is_symlink(): fp.chmod(0o600)
 _write_case_json(case_state/'namespace.json',cleanup_live_namespace)
 _write_case_json(case_state/'registry.json',{'tags':cleanup_base_tags,'versions':cleanup_base_versions})
 fixture={'root':case_root,'receipts':case_receipts,'artifacts':case_artifacts,'state':case_state,'trace':case_root/'calls.jsonl','spec':spec}
 cleanup_failure_fixtures[spec['name']]=fixture
 assert (case_receipts/'controller-runtime-authorization.json').read_bytes()==cleanup_auth_path.read_bytes()
 assert (case_receipts/'pilot-deadline.json').read_bytes()==cleanup_deadline_raw
 assert all(type(x) is str for x in [str(entry_path),'cleanup','--descriptor',str(cleanup_descriptor),'--receipt-dir',str(case_receipts),'--artifact-dir',str(case_artifacts)])
 assert all(p.is_file() and not p.is_symlink() and stat.S_IMODE(p.stat().st_mode)==0o600 for p in (case_receipts/'controller-runtime-authorization.json',case_receipts/'pilot-deadline.json',case_receipts/'kubernetes-ownership'/('namespace-'+namespace_name+'.json'),case_receipts/'kubernetes-ownership'/('namespace-'+namespace_name+'.intent.json')))
 assert stat.S_IMODE(case_state.joinpath('registry.json').stat().st_mode)==0o600 and stat.S_IMODE(case_state.joinpath('namespace.json').stat().st_mode)==0o600
assert len(cleanup_failure_fixtures)==len(cleanup_failure_specs)==8
cleanup_state_before={str(p):sha(p.read_bytes()) for p in cleanup_state_paths if p.is_file()}
cleanup_calls_before=verify_tool_log.read_text().splitlines() if verify_tool_log.exists() else []
cleanup_proc=subprocess.run(cleanup_argv,capture_output=True,text=True,env=cleanup_env)
cleanup_calls_after=verify_tool_log.read_text().splitlines() if verify_tool_log.exists() else []
cleanup_deadline_after=cleanup_deadline_path.read_bytes()
cleanup_state_after={str(p):sha(p.read_bytes()) for p in cleanup_state_paths if p.is_file()}
cleanup_provider_calls=[json.loads(x) for x in cleanup_transport_trace.read_text().splitlines()]
cleanup_control_results=[]
contract_module=None
for spec in cleanup_case_specs:
 fixture=cleanup_case_fixtures[spec['name']]; fixture['trace'].write_text('')
 case_env=cleanup_env.copy(); case_env.update({'RUN_CLEANUP_STATE':str(fixture['state']),'RUN_CLEANUP_TRACE':str(fixture['trace']),'RUN_CLEANUP_VARIANT':spec.get('variant','positive')})
 case_argv=[str(entry_path),'cleanup','--descriptor',str(cleanup_descriptor),'--receipt-dir',str(fixture['receipts']),'--artifact-dir',str(fixture['artifacts'])]
 if spec.get('clock'):
  if contract_module is None:
   contract_path=pathlib.Path(entry_path).with_name('sift-pilot-contract.py'); module_spec=importlib.util.spec_from_file_location('sift_pilot_cleanup_qa_contract',contract_path); contract_module=importlib.util.module_from_spec(module_spec); sys.modules[module_spec.name]=contract_module; module_spec.loader.exec_module(contract_module)
  deadline_doc=json.loads(cleanup_deadline_raw); now_value=deadline_doc['deadline_monotonic_ns']+(100_000_000_000 if spec['clock']=='grace' else 301_000_000_000)
  class CleanupArgs: pass
  args=CleanupArgs(); args.descriptor=str(cleanup_descriptor); args.receipt_dir=str(fixture['receipts']); args.artifact_dir=str(fixture['artifacts'])
  class CleanupProvider:
   def call(self,argv,*,deadline_monotonic_ns,input_bytes=None,capture_output=True,stdout_limit=None):
    result=subprocess.run(argv,input=input_bytes,stdout=subprocess.PIPE if capture_output else subprocess.DEVNULL,stderr=subprocess.PIPE if capture_output else subprocess.DEVNULL,env=case_env,timeout=20)
    return SimpleNamespace(returncode=result.returncode,stdout=result.stdout or b'',stderr=result.stderr or b'')
  try:
   contract_module._cleanup_completed_run(args,provider=CleanupProvider(),clock_ns=lambda:now_value); case_exit=0; case_error=''
  except Exception as exc: case_exit=1; case_error=str(exc)
  calls=[json.loads(x) for x in fixture['trace'].read_text().splitlines()] if fixture['trace'].exists() else []
  passed=(case_exit==0 and spec['clock']=='grace' and (fixture['receipts']/'pilot-cleanup-receipt.json').is_file()) or (case_exit!=0 and spec['clock']=='expired' and 'cleanup-only grace expired' in case_error and not calls and not (fixture['receipts']/'pilot-cleanup-receipt.json').exists())
  registry_end=json.loads((fixture['state']/'registry.json').read_text()); delete_effects=[x.get('effect') for x in calls if x.get('effect') is not None]
  cleanup_control_results.append({'name':spec['name'],'method':'same production _cleanup_completed_run with declared clock_ns and finite provider','exit':case_exit,'diagnostic':case_error,'expected':spec['guard'],'provider_calls':len(calls),'calls':calls,'delete_effects':delete_effects,'registry_end':registry_end,'clock_ns':now_value,'original_deadline_ns':deadline_doc['deadline_monotonic_ns'],'passed':bool(passed),'terminal_receipt_exists':(fixture['receipts']/'pilot-cleanup-receipt.json').is_file()})
  continue
 case_proc=subprocess.run(case_argv,capture_output=True,text=True,env=case_env,timeout=30)
 calls=[json.loads(x) for x in fixture['trace'].read_text().splitlines()] if fixture['trace'].exists() else []
 case_registry_deletes=[x for x in calls if x['argv'][0]=='gcloud' and len(x['argv'])>4 and x['argv'][3] in ('tags','images') and x['argv'][4]=='delete']
 if spec['guard']=='exit 0':
  passed=case_proc.returncode==0 and any((x.get('effect') or {}).get('deleted') is True for x in calls) and any('NotFound' in x.get('stderr','') for x in calls) and (fixture['receipts']/'pilot-cleanup-receipt.json').is_file()
 elif spec['name']=='namespace_recreated_after_delete':
  passed=case_proc.returncode!=0 and spec['guard'] in case_proc.stderr and any((x.get('effect') or {}).get('deleted') is True for x in calls) and not case_registry_deletes
 elif spec['name']=='terminal_cleanup_receipt': passed=case_proc.returncode!=0 and spec['guard'] in case_proc.stderr and not calls
 else: passed=case_proc.returncode!=0 and spec['guard'] in case_proc.stderr
 if spec.get('variant')=='tag_swap_after_namespace_wait': passed=passed and any(x['argv'][:4]==['gcloud','artifacts','docker','tags'] and x['argv'][4]=='list' for x in calls if len(x['argv'])>4) and not case_registry_deletes
 if spec.get('variant')=='shared_index_after_namespace_wait': passed=passed and (fixture['state']/'absent').is_file() and not case_registry_deletes
 if spec.get('variant')=='shared_index_after_tag_delete': passed=passed and len(case_registry_deletes)==1 and case_registry_deletes[0]['argv'][3:5]==['tags','delete'] and case_registry_deletes[0]['exit']==0
 registry_end=json.loads((fixture['state']/'registry.json').read_text()); delete_effects=[x.get('effect') for x in calls if x.get('effect') is not None]
 cleanup_control_results.append({'name':spec['name'],'method':'actual cleanup CLI with finite PATH fake provider','exit':case_proc.returncode,'diagnostic':case_proc.stderr.strip(),'expected':spec['guard'],'provider_calls':len(calls),'calls':calls,'delete_effects':delete_effects,'registry_end':registry_end,'passed':bool(passed),'namespace_absent':(fixture['state']/'absent').exists(),'cleanup_receipt_exists':(fixture['receipts']/'pilot-cleanup-receipt.json').is_file(),'cleanup_status_exists':(fixture['receipts']/'pilot-cleanup-status.json').is_file()})
cleanup_failure_results=[]
for spec in cleanup_failure_specs:
 fixture=cleanup_failure_fixtures[spec['name']]; fixture['trace'].write_text('')
 case_env=cleanup_env.copy(); case_env.update({'RUN_CLEANUP_STATE':str(fixture['state']),'RUN_CLEANUP_TRACE':str(fixture['trace']),'RUN_CLEANUP_VARIANT':spec['variant']})
 case_argv=[str(entry_path),'cleanup','--descriptor',str(cleanup_descriptor),'--receipt-dir',str(fixture['receipts']),'--artifact-dir',str(fixture['artifacts'])]
 assert all(type(x) is str for x in case_argv) and case_argv[0]==str(entry_path) and case_argv[1:3]==['cleanup','--descriptor']
 case_proc=subprocess.run(case_argv,capture_output=True,text=True,env=case_env,timeout=30)
 calls=[json.loads(x) for x in fixture['trace'].read_text().splitlines()]
 tag_delete=next((x for x in calls if x['argv']==['gcloud','artifacts','docker','tags','delete',cleanup_repo+':'+cleanup_tag,'--project=axiom-502607','--quiet']),None)
 index_delete=next((x for x in calls if x['argv']==['gcloud','artifacts','docker','images','delete',cleanup_repo+'@'+cleanup_digest,'--project=axiom-502607','--quiet']),None)
 tags_reads=[x for x in calls if x['argv']==['gcloud','artifacts','docker','tags','list',cleanup_repo,'--project=axiom-502607','--format=json']]
 version_reads=[x for x in calls if x['argv']==['gcloud','artifacts','versions','list','--package='+cleanup_package_name,'--repository=courier','--location=asia-east1','--project=axiom-502607','--format=json']]
 state_end=json.loads((fixture['state']/'registry.json').read_text()); target_tag=cleanup_package+'/tags/'+cleanup_tag; target_version=cleanup_package+'/versions/'+cleanup_digest.replace(':','%3A')
 tag_present=any(x.get('tag')==target_tag for x in state_end['tags']); version_present=any(x.get('name') in (target_version,target_version.replace('%3A',':')) for x in state_end['versions'])
 receipt_exists=(fixture['receipts']/'pilot-cleanup-receipt.json').is_file()
 namespace_absent=(fixture['state']/'absent').is_file()
 expected_guard=spec['guard'] in case_proc.stderr
 if spec['delete']=='tag':
  causal=tag_delete is not None and tag_delete['exit']==1 and ((tag_delete.get('effect') or {}).get('deleted_tag')==cleanup_package+'/tags/'+cleanup_tag) is (spec['effect']=='applied_uncertain') and index_delete is None
  state_ok=tag_present is (spec['effect']=='unchanged') and version_present and namespace_absent
 elif spec['delete']=='index':
  causal=tag_delete is not None and tag_delete['exit']==0 and index_delete is not None and index_delete['exit']==1 and ((index_delete.get('effect') or {}).get('deleted_version')==cleanup_package+'/versions/'+cleanup_digest.replace(':','%3A')) is (spec['effect']=='applied_uncertain')
  state_ok=not tag_present and version_present is (spec['effect']=='unchanged') and namespace_absent
 elif spec['delete']=='final_tags':
  causal=tag_delete is not None and tag_delete['exit']==0 and index_delete is not None and index_delete['exit']==0 and len(tags_reads)==4 and tags_reads[-1]['exit']==1 and len(version_reads)==3
  state_ok=not tag_present and not version_present and namespace_absent
 elif spec['delete']=='final_versions':
  causal=tag_delete is not None and tag_delete['exit']==0 and index_delete is not None and index_delete['exit']==0 and len(tags_reads)==4 and tags_reads[-1]['exit']==0 and len(version_reads)==4 and version_reads[-1]['exit']==1
  state_ok=not tag_present and not version_present and namespace_absent
 elif spec['delete']=='final_tag':
  causal=tag_delete is not None and tag_delete['exit']==0 and index_delete is not None and index_delete['exit']==0 and len(tags_reads)==4 and tags_reads[-1]['exit']==0 and target_tag in [x.get('tag') for x in (tags_reads[-1].get('stdout_json') or [])]
  state_ok=tag_present and not version_present and namespace_absent
 else:
  causal=tag_delete is not None and tag_delete['exit']==0 and index_delete is not None and index_delete['exit']==0 and len(tags_reads)==4 and tags_reads[-1]['exit']==0 and len(version_reads)==4 and version_reads[-1]['exit']==0 and any(x.get('name') in (target_version,target_version.replace('%3A',':')) for x in (version_reads[-1].get('stdout_json') or []))
  state_ok=not tag_present and version_present and namespace_absent
 unrelated_ok=any(x.get('tag')==cleanup_package+'/tags/synthetic-retained-tag' for x in state_end['tags']) and any(x.get('name')==cleanup_package+'/versions/'+cleanup_other_digest for x in state_end['versions'])
 passed=case_proc.returncode!=0 and expected_guard and causal and state_ok and unrelated_ok and not receipt_exists
 cleanup_failure_results.append({'name':spec['name'],'method':'actual cleanup CLI with finite conditional synthetic provider; uncertainty is simulated provider result, not elapsed timeout','exit':case_proc.returncode,'diagnostic':case_proc.stderr.strip(),'expected_guard':spec['guard'],'intended_guard_reached':expected_guard,'provider_calls':calls,'tag_delete_exit':tag_delete['exit'] if tag_delete else None,'index_delete_exit':index_delete['exit'] if index_delete else None,'final_tag_read_exit':tags_reads[-1]['exit'] if tags_reads else None,'final_version_read_exit':version_reads[-1]['exit'] if version_reads else None,'namespace_absent':namespace_absent,'main_tag_present_after':tag_present,'main_index_present_after':version_present,'unrelated_rows_preserved':unrelated_ok,'terminal_receipt_exists':receipt_exists,'passed':bool(passed)})
cleanup_delete=[x for x in cleanup_provider_calls if x['argv'][:2]==['kubectl','delete']]
cleanup_wait=[x for x in cleanup_provider_calls if x['argv'][:2]==['kubectl','wait']]
cleanup_final_not_found=any(x['argv']==namespace_transport['final_get_argv'] and x['exit']==1 and 'NotFound' in x['stderr'] for x in cleanup_provider_calls)
cleanup_delete_payload=cleanup_delete[0].get('stdin_json') if cleanup_delete else None
cleanup_raw_delete_proven=bool(cleanup_delete and cleanup_delete[0]['exit']==0 and cleanup_delete_payload==namespace_transport['delete_stdin_predicate'] and (cleanup_delete[0].get('effect') or {}).get('deleted') is True)
cleanup_receipt_exists=ns_receipt.is_file() and json.loads(ns_receipt.read_text()).get('uid')==namespace['metadata']['uid']
cleanup_deleted_tag=any(x['argv']==['gcloud','artifacts','docker','tags','delete',cleanup_repo+':'+cleanup_tag,'--project=axiom-502607','--quiet'] and x['exit']==0 for x in cleanup_provider_calls)
cleanup_deleted_index=any(x['argv']==['gcloud','artifacts','docker','images','delete',cleanup_repo+'@'+cleanup_digest,'--project=axiom-502607','--quiet'] and x['exit']==0 for x in cleanup_provider_calls)
cleanup_deletion_receipt_path=cleanup_ownership_root/('deleted-namespace-'+namespace_name+'.json')
cleanup_deletion_receipt=json.loads(cleanup_deletion_receipt_path.read_text()) if cleanup_deletion_receipt_path.is_file() else {}
cleanup_expected_deletion={'schema':'axiom.gcp.kubernetes-deletion.v1','resource_type':'namespace','name':namespace_name,'project_id':'axiom-502607','run_id':cleanup_d['run_id'],'acceptance_acquisition_id':cleanup_acq,'uid':namespace['metadata']['uid'],'status':'absent'}
cleanup_deletion_matches=all(cleanup_deletion_receipt.get(k)==v for k,v in cleanup_expected_deletion.items()) and isinstance(cleanup_deletion_receipt.get('deleted_at'),str)
cleanup_exact_absence=(cleanup_transport_state/'absent').is_file() and (cleanup_transport_state/'delete-options.json').is_file() and cleanup_final_not_found and cleanup_receipt_exists and cleanup_deletion_matches
cleanup_inventory_calls=[x for x in cleanup_provider_calls if (x['argv'][:4]==['gcloud','artifacts','docker','tags'] and len(x['argv'])>4 and x['argv'][4]=='list') or x['argv'][:4]==['gcloud','artifacts','versions','list']]
cleanup_final_tag_read=next((x for x in reversed(cleanup_provider_calls) if x['argv'][:4]==['gcloud','artifacts','docker','tags','list'][:4]),None)
cleanup_final_version_read=next((x for x in reversed(cleanup_provider_calls) if x['argv'][:4]==['gcloud','artifacts','versions','list']),None)
cleanup_final_tags=cleanup_final_tag_read.get('stdout_json') if cleanup_final_tag_read else None
cleanup_final_versions=cleanup_final_version_read.get('stdout_json') if cleanup_final_version_read else None
cleanup_expected_tags=[x for x in cleanup_base_tags if x['tag']!=cleanup_package+'/tags/'+cleanup_tag]
cleanup_expected_versions=[x for x in cleanup_base_versions if x['name']!=cleanup_package+'/versions/'+cleanup_digest]
cleanup_inventory_absence=(cleanup_final_tags==cleanup_expected_tags and cleanup_final_versions==cleanup_expected_versions)
cleanup_terminal_path=cleanup_receipts/'pilot-cleanup-receipt.json'; cleanup_terminal=json.loads(cleanup_terminal_path.read_text()) if cleanup_terminal_path.is_file() else {}
cleanup_terminal_valid=cleanup_terminal.get('descriptor_sha256')==cleanup_auth.get('descriptor_sha256') and cleanup_terminal.get('source_commit')==cleanup_d['source_commit'] and cleanup_terminal.get('run_id')==cleanup_d['run_id'] and cleanup_terminal.get('namespace_uid')==namespace['metadata']['uid'] and cleanup_terminal.get('main_image_digest')==cleanup_digest and cleanup_terminal.get('namespace_absent') is True and cleanup_terminal.get('main_tag_absent') is True and cleanup_terminal.get('main_index_absent') is True and cleanup_terminal.get('production_accepted') is False
cleanup_positive=(cleanup_proc.returncode==0 and cleanup_raw_delete_proven and cleanup_exact_absence and cleanup_deleted_tag and cleanup_deleted_index and cleanup_inventory_absence and cleanup_terminal_valid and sum(1 for x in cleanup_inventory_calls if x['exit']==0)==8 and sum(1 for x in cleanup_provider_calls if not x.get('matched'))==0)
cleanup_probe={'argv':cleanup_argv,'exit':cleanup_proc.returncode,'stdout':cleanup_proc.stdout.strip(),'stderr':cleanup_proc.stderr.strip(),'same_successful_cost_run_verify_baseline':True,'descriptor_sha256':cleanup_descriptor_sha,'authority_sha256':cleanup_auth_sha,'deadline_before':cleanup_deadline_before,'deadline_unchanged':cleanup_deadline_after==cleanup_deadline_raw,'run_receipt_sha256':sha((cleanup_receipts/'pilot-run-receipt.json').read_bytes()),'verify_receipt_sha256':sha(cleanup_verify_receipt),'namespace_fixture':{'name':namespace_name,'uid':namespace['metadata']['uid'],'four_labels':labels,'native_metadata_name_label':cleanup_live_namespace['metadata']['labels'].get('kubernetes.io/metadata.name'),'manifest_sha256':sha(ns_manifest_bytes),'intent_sha256':sha(ns_intent.read_bytes()),'ownership_receipt_sha256':sha(ns_receipt.read_bytes()),'uid_matches_run_receipt':ns_receipt_value['uid']==cleanup_run_receipt['namespace_uid']},'provider_call_prefix':cleanup_provider_calls,'provider_call_count':len(cleanup_provider_calls),'unlisted_fake_argv_count':sum(1 for x in cleanup_provider_calls if not x.get('matched')),'required_file_modes':cleanup_mode_owner_sizes,'fixture_files_mode_0600':all(x['valid'] for x in cleanup_mode_owner_sizes),'raw_delete_stdin':cleanup_delete_payload,'raw_delete_proven':cleanup_raw_delete_proven,'namespace_wait_calls':len(cleanup_wait),'deletion_receipt':cleanup_deletion_receipt,'exact_not_found_and_receipt':cleanup_exact_absence,'tag_delete_proven':cleanup_deleted_tag,'index_delete_proven':cleanup_deleted_index,'successful_inventory_reads':sum(1 for x in cleanup_inventory_calls if x['exit']==0),'final_tag_inventory':cleanup_final_tags,'final_version_inventory':cleanup_final_versions,'unrelated_rows_preserved':cleanup_inventory_absence,'terminal_receipt':cleanup_terminal,'terminal_receipt_valid':cleanup_terminal_valid,'cleanup_positive_passed':cleanup_positive,'cleanup_controls_counted':sum(1 for x in cleanup_control_results if x['passed']),'cleanup_controls_unexecuted':sum(1 for x in cleanup_control_results if not x['passed'])}
cleanup_binding={'schema':'faberline.aw.sift-pilot.qa-owned-cleanup-final-provider-binding.v1','assignment_sha256':'e15609669badf878bb5561d8335985e800784c55317ae2ff0a9c12e9f85aa45f','native_label_resolution_sha256':'14fc45cb293681e65402d70cf0262d5d7562b451792fc9027f5e4b90d020261b','registry_cli_fact_sha256':'cf93d2f581674b7efa0596c573ae8dd5e05e9443777d158294357b81f1b540ea','registry_version_metadata_fact_sha256':'8816050cb6ce0eff0a3699a0c408afe4f1b77f2e854db2c449f31ccb3ba5882d','synthetic_inputs_only':True,'source_callbacks_executed':False,'cleanup_probe':cleanup_probe,'namespace_transport':namespace_transport,'registry_transport':{'provider_calls':cleanup_provider_calls,'responses':{'describe':{'image_summary':{'digest':cleanup_digest,'fully_qualified_digest':cleanup_repo+'@'+cleanup_digest}},'tags':cleanup_base_tags,'versions':cleanup_base_versions},'version_rows_are_top_level_converted_sdk_objects':True,'required_refreshes':['after namespace absence before tag delete','after tag delete before index delete','after both deletes'],'synthetic_only':True,'no_cloud_commands_executed':True},'namespace_artifacts':{p.name:p.read_text() for p in (ns_manifest,ns_intent,ns_receipt)},'cleanup_control_results':cleanup_control_results,'cleanup_controls':{'executed':len(cleanup_control_results),'counted':sum(1 for x in cleanup_control_results if x['passed']),'unexecuted':len(cleanup_case_specs)-len(cleanup_control_results)}}
cleanup_binding_path=pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-owned-cleanup-final-provider-binding.json'); cleanup_binding_bytes=(json.dumps(cleanup_binding,sort_keys=True,separators=(',',':'))+'\n').encode(); cleanup_binding_path.write_bytes(cleanup_binding_bytes); cleanup_binding_path.chmod(0o600)
cleanup_report_path=pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-owned-cleanup-final-report.json')
cleanup_control_failures=[x['name'] for x in cleanup_control_results if not x['passed']]
cleanup_report={'schema':'faberline.aw.sift-pilot.qa-owned-cleanup-final-report.v1','assignment_sha256':'e15609669badf878bb5561d8335985e800784c55317ae2ff0a9c12e9f85aa45f','native_label_resolution_sha256':'14fc45cb293681e65402d70cf0262d5d7562b451792fc9027f5e4b90d020261b','actual_main_exit':cleanup_proc.returncode,'cleanup_positive_passed':cleanup_positive,'cleanup_controls_expected':len(cleanup_case_specs),'cleanup_controls_executed':len(cleanup_control_results),'cleanup_controls_counted':len(cleanup_control_results)-len(cleanup_control_failures),'cleanup_controls_unexecuted':len(cleanup_case_specs)-len(cleanup_control_results),'cleanup_control_failures':cleanup_control_failures,'raw_delete_stdin_proven':cleanup_raw_delete_proven,'exact_not_found_and_receipt':cleanup_exact_absence,'tag_delete_proven':cleanup_deleted_tag,'index_delete_proven':cleanup_deleted_index,'final_inventory_proves_exact_absence':cleanup_inventory_absence,'terminal_receipt_valid':cleanup_terminal_valid,'unrelated_rows_preserved':cleanup_inventory_absence,'successful_inventory_reads':cleanup_probe['successful_inventory_reads'],'unlisted_fake_argv_count':cleanup_probe['unlisted_fake_argv_count'],'required_file_modes_valid':cleanup_probe['fixture_files_mode_0600'],'preserved_prior_matrices':True,'full_phase_acceptance':False,'failure_list':([] if cleanup_positive and not cleanup_control_failures else ([cleanup_proc.stderr.strip() or 'cleanup positive transport/assertion incomplete'] if not cleanup_positive else [])+cleanup_control_failures),'provider_binding_path':str(cleanup_binding_path),'provider_binding_sha256':hashlib.sha256(cleanup_binding_bytes).hexdigest(),'safety_sha256':hashlib.sha256(pathlib.Path('/Users/chrischeng/faberlines/aw/.claude/worktrees/aw-sift-pilot-local-v1/acceptance/gcp/tests/sift_pilot_safety.sh').read_bytes()).hexdigest(),'check_sha256':hashlib.sha256(pathlib.Path('/Users/chrischeng/faberlines/aw/.claude/worktrees/aw-sift-pilot-local-v1/acceptance/gcp/scripts/check.sh').read_bytes()).hexdigest()}
cleanup_report_path.write_text(json.dumps(cleanup_report,sort_keys=True,separators=(',',':'))+'\n'); cleanup_report_path.chmod(0o600)
assert cleanup_probe['fixture_files_mode_0600'] and cleanup_probe['deadline_unchanged'] and cleanup_probe['unlisted_fake_argv_count']==0
assert cleanup_report_path.stat().st_size<=16384 and len(cleanup_report_path.read_text().splitlines())<=100
failure_binding={'schema':'faberline.aw.sift-pilot.qa-cleanup-failure-proof-binding.v1','assignment_sha256':'6bf6df39cb9cb880974a9ed6fad35efce479cee05a2f71ffcb28563774323d40','synthetic_only':True,'source_callbacks_executed':False,'base_positive':cleanup_probe,'prior_cleanup_controls':cleanup_control_results,'failure_controls':cleanup_failure_results,'failure_control_count':len(cleanup_failure_results),'failure_control_names':[x['name'] for x in cleanup_failure_specs],'provider_model':{'uncertain_delete':'provider returns nonzero after applying exact deletion; this is a simulated uncertain response, not elapsed time','final_absence':'actual cleanup main must reject failed or still-present final full inventory and must not write terminal receipt'},'source_sha256':{rel:hashlib.sha256(pathlib.Path(rel).read_bytes()).hexdigest() for rel in ['acceptance/gcp/scripts/sift-pilot-contract.py','acceptance/gcp/scripts/sift-pilot.sh','acceptance/gcp/scripts/test_sift_pilot_contract.py']}}
failure_binding_path=pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-cleanup-failure-proof-binding.json'); failure_binding_bytes=(json.dumps(failure_binding,sort_keys=True,separators=(',',':'))+'\n').encode(); failure_binding_path.write_bytes(failure_binding_bytes); failure_binding_path.chmod(0o600)
failure_report_path=pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-cleanup-failure-proof-report.json')
failure_control_failures=[x['name'] for x in cleanup_failure_results if not x['passed']]
failure_report={'schema':'faberline.aw.sift-pilot.qa-cleanup-failure-proof-report.v1','assignment_sha256':'6bf6df39cb9cb880974a9ed6fad35efce479cee05a2f71ffcb28563774323d40','prior_cleanup_positive_passed':cleanup_positive,'prior_cleanup_controls_expected':26,'prior_cleanup_controls_counted':cleanup_report['cleanup_controls_counted'],'failure_controls_expected':8,'failure_controls_executed':len(cleanup_failure_results),'failure_controls_counted':len(cleanup_failure_results)-len(failure_control_failures),'failure_control_failures':failure_control_failures,'failure_control_results':[{'name':x['name'],'exit':x['exit'],'guard':x['expected_guard'],'guard_reached':x['intended_guard_reached'],'namespace_absent':x['namespace_absent'],'main_tag_present_after':x['main_tag_present_after'],'main_index_present_after':x['main_index_present_after'],'unrelated_rows_preserved':x['unrelated_rows_preserved'],'terminal_receipt_exists':x['terminal_receipt_exists'],'passed':x['passed']} for x in cleanup_failure_results],'provider_uncertainty_method':'finite fake returns nonzero after applying deletion; no real timeout elapsed','preserved_prior_matrices':True,'full_phase_acceptance':False,'failure_list':failure_control_failures,'provider_binding_path':str(failure_binding_path),'provider_binding_sha256':hashlib.sha256(failure_binding_bytes).hexdigest(),'safety_sha256':hashlib.sha256(pathlib.Path('/Users/chrischeng/faberlines/aw/.claude/worktrees/aw-sift-pilot-local-v1/acceptance/gcp/tests/sift_pilot_safety.sh').read_bytes()).hexdigest(),'check_sha256':hashlib.sha256(pathlib.Path('/Users/chrischeng/faberlines/aw/.claude/worktrees/aw-sift-pilot-local-v1/acceptance/gcp/scripts/check.sh').read_bytes()).hexdigest()}
failure_report_path.write_text(json.dumps(failure_report,sort_keys=True,separators=(',',':'))+'\n'); failure_report_path.chmod(0o600)
assert len(failure_control_failures)==0 and len(cleanup_failure_results)==len(cleanup_failure_specs)==8
assert failure_report_path.stat().st_size<=16384 and len(failure_report_path.read_text().splitlines())<=100
assert failure_binding_path.stat().st_mode & 0o777==0o600 and failure_report_path.stat().st_mode & 0o777==0o600
# Probe the real run CLI with the cost input truly absent.
runtime_facts_root=runroot/'runtime-facts-missing-cost'; shutil.rmtree(runtime_facts_root,ignore_errors=True); shutil.copytree(seed_root,runtime_facts_root); runtime_observations=runtime_facts_root/'observations'
assert all((runtime_observations/response_name).is_file() for _,response_name in allowed)
runtime_facts_rec=runtime_facts_root/'receipts'; runtime_facts_art=runtime_facts_root/'artifacts'; runtime_facts_private=runtime_facts_root/'private'; runtime_facts_data=runtime_facts_private/'data'
runtime_seed_node_path=runtime_observations/'response-00.json'; runtime_seed_node=json.loads(runtime_seed_node_path.read_text()); runtime_seed_node['items'][0]['metadata'].setdefault('labels',{})['cloud.google.com/gke-nodepool']='acceptance-pool'; runtime_seed_node_path.write_text(json.dumps(runtime_seed_node,sort_keys=True,separators=(',',':'))+'\n'); runtime_seed_node_path.chmod(0o600)
runtime_facts_cost=runtime_facts_rec/'controller-cost-inputs.json'; runtime_facts_observation=runtime_facts_rec/'cost-observation.json'; runtime_facts_path=runtime_facts_rec/'runtime-facts.json'
for stale_path in (runtime_facts_cost,runtime_facts_observation,runtime_facts_path,runtime_facts_rec/'pilot-run-receipt.json',runtime_facts_rec/'pilot-verify-receipt.json'): stale_path.unlink(missing_ok=True)
runtime_facts_authority=runtime_facts_rec/'controller-runtime-authorization.json'; runtime_facts_authority_raw=runtime_facts_authority.read_bytes(); runtime_facts_auth=json.loads(runtime_facts_authority_raw); runtime_facts_deadline=runtime_facts_rec/'pilot-deadline.json'; runtime_facts_deadline_raw=runtime_facts_deadline.read_bytes(); runtime_facts_deadline_doc=json.loads(runtime_facts_deadline_raw)
runtime_map_path=runtime_facts_private/'private-input-map.json'; runtime_map=json.loads(runtime_map_path.read_text()); runtime_map['trial-credentials']['data_dir']=str(runtime_facts_data); runtime_map_path.write_text(json.dumps(runtime_map,sort_keys=True,separators=(',',':'))+'\n'); runtime_map_path.chmod(0o600)
def _runtime_private_digest(folder):
 digest=hashlib.sha256(); members=sorted(x for x in folder.iterdir() if x.is_file() and not x.is_symlink())
 for member in members:
  raw=member.read_bytes(); digest.update(member.name.encode()+b'\0'+len(raw).to_bytes(8,'big')+raw)
 return {'count':len(members),'bytes':sum(x.stat().st_size for x in members),'sha256':digest.hexdigest()}
runtime_private_before=_runtime_private_digest(runtime_facts_data); runtime_authority_sha=hashlib.sha256(runtime_facts_authority_raw).hexdigest()
runtime_facts_rows=[]
for allowed_argv,response_name in allowed:
 exact_argv=list(allowed_argv)
 if exact_argv[0]=='openssl': exact_argv[-1]=str(runtime_facts_data/'leaf')
 runtime_facts_rows.append({'argv':exact_argv,'response':str(obs/response_name)})
runtime_facts_config=runroot/'runtime-facts-missing-cost-allowed.json'; runtime_facts_config.write_text(json.dumps(runtime_facts_rows,separators=(',',':'))+'\n'); runtime_facts_config.chmod(0o600)
runtime_facts_state=runroot/'runtime-facts-missing-cost-state'; shutil.rmtree(runtime_facts_state,ignore_errors=True); runtime_facts_state.mkdir(mode=0o700); (runtime_facts_state/'files').mkdir(mode=0o700)
runtime_facts_log=runroot/'runtime-facts-missing-cost-calls.jsonl'; runtime_facts_log.write_text('')
runtime_facts_env=env.copy(); runtime_facts_env.pop('RUN_FAKE_MUTATION',None); runtime_facts_env.update({'RUN_FAKE_LOG':str(runtime_facts_log),'RUN_FAKE_ALLOWED':str(runtime_facts_config),'RUN_FAKE_STATE':str(runtime_facts_state),'RUN_FAKE_RECEIPT':str(runtime_facts_rec),'SIFT_PILOT_PRIVATE_ROOT':str(runtime_facts_private)})
runtime_facts_argv=[str(entry_path),'run','--descriptor',str(runtime_facts_root/'descriptor.json'),'--receipt-dir',str(runtime_facts_rec),'--artifact-dir',str(runtime_facts_art)]
assert all(type(x) is str for x in runtime_facts_argv) and runtime_facts_argv[1:3]==['run','--descriptor'] and not runtime_facts_cost.exists() and not runtime_facts_observation.exists() and not runtime_facts_path.exists()
assert runtime_facts_deadline_doc['deadline_monotonic_ns']-runtime_facts_deadline_doc['started_monotonic_ns']==5_400_000_000_000
runtime_facts_proc=subprocess.run(runtime_facts_argv,capture_output=True,text=True,env=runtime_facts_env,timeout=60)
runtime_facts_calls=[json.loads(x) for x in runtime_facts_log.read_text().splitlines() if x]
runtime_facts_authority_same=runtime_facts_authority.read_bytes()==runtime_facts_authority_raw; runtime_private_after=_runtime_private_digest(runtime_facts_data); runtime_private_same=runtime_private_after==runtime_private_before
runtime_deadline_after=runtime_facts_deadline.read_bytes() if runtime_facts_deadline.is_file() else b''; runtime_deadline_same=runtime_deadline_after==runtime_facts_deadline_raw
runtime_expected_reads={'nodes':['kubectl','get','nodes','-o','json'],'pods':['kubectl','get','pods','--all-namespaces','-o','json'],'cluster':['gcloud','container','clusters','describe','axiom-operator-acceptance','--zone=asia-east1-a','--project=axiom-502607','--format=json'],'instance':['gcloud','compute','instances','describe',runtime_facts_auth['node']['name'],'--zone=asia-east1-a','--project=axiom-502607','--format=json']}
runtime_instance_response=json.loads(next((runtime_observations/q).read_text() for a,q in allowed if a==runtime_expected_reads['instance'])); runtime_disk_name=runtime_instance_response['disks'][0]['source'].rsplit('/',1)[-1]
runtime_expected_reads['disk']=['gcloud','compute','disks','describe',runtime_disk_name,'--zone=asia-east1-a','--project=axiom-502607','--format=json']
runtime_read_proof={k:{'argv':a,'count':sum(x['argv']==a for x in runtime_facts_calls),'exit':next((x['returncode'] for x in runtime_facts_calls if x['argv']==a),None),'stdout_sha256':next((x['stdout_sha256'] for x in runtime_facts_calls if x['argv']==a),None)} for k,a in runtime_expected_reads.items()}
runtime_mutations=[x for x in runtime_facts_calls if (x['argv'][0]=='kubectl' and len(x['argv'])>1 and x['argv'][1] in ('create','apply','patch','delete','exec')) or (x['argv'][0]=='gcloud' and len(x['argv'])>1 and x['argv'][1] in ('create','delete','update','patch','set'))]
runtime_facts_doc=None; runtime_facts_valid=False; runtime_facts_errors=[]
if runtime_facts_path.is_file() and not runtime_facts_path.is_symlink():
 try: runtime_facts_doc=json.loads(runtime_facts_path.read_text())
 except Exception as exc: runtime_facts_errors.append(type(exc).__name__)
 if isinstance(runtime_facts_doc,dict):
  expected_top={'schema','descriptor_sha256','authorization_sha256','target_sha256','observed_at','node','machine_type','boot_disk','deadline','response_sha256'}
  runtime_disk_response=json.loads(next((runtime_observations/q).read_text() for a,q in allowed if a==runtime_expected_reads['disk']))
  canon=lambda value:json.dumps(value,sort_keys=True,separators=(',',':'),ensure_ascii=False).encode()
  expected={'schema':'faberline.aw.sift-pilot.runtime-facts.v1','descriptor_sha256':ds,'authorization_sha256':runtime_authority_sha,'target_sha256':hashlib.sha256(canon(runtime_facts_auth['target'])).hexdigest(),'node':{'name':runtime_facts_auth['node']['name'],'uid':runtime_facts_auth['node']['uid'],'allocatable':runtime_facts_auth['node']['allocatable']},'machine_type':runtime_instance_response.get('machineType','').rsplit('/',1)[-1],'boot_disk':{'type':runtime_disk_response.get('type','').rsplit('/',1)[-1],'gib':int(runtime_disk_response.get('sizeGb',0))},'deadline':{'started_monotonic_ns':runtime_facts_deadline_doc['started_monotonic_ns'],'deadline_monotonic_ns':runtime_facts_deadline_doc['deadline_monotonic_ns']},'response_sha256':{k:runtime_read_proof[k]['stdout_sha256'] for k in ('nodes','pods','cluster','instance','disk')}}
  if set(runtime_facts_doc)!=expected_top: runtime_facts_errors.append('top-level closed schema differs')
  for k,v in expected.items():
   if k!='schema' and runtime_facts_doc.get(k)!=v: runtime_facts_errors.append(k+' binding differs')
  import re
  if runtime_facts_doc.get('schema')!=expected['schema'] or not isinstance(runtime_facts_doc.get('observed_at'),str) or not re.fullmatch(r'\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ',runtime_facts_doc['observed_at']): runtime_facts_errors.append('schema or observed UTC invalid')
  if set(runtime_facts_doc.get('node',{}))!={'name','uid','allocatable'} or set(runtime_facts_doc.get('boot_disk',{}))!={'type','gib'} or set(runtime_facts_doc.get('deadline',{}))!={'started_monotonic_ns','deadline_monotonic_ns'} or set(runtime_facts_doc.get('response_sha256',{}))!={'nodes','pods','cluster','instance','disk'}: runtime_facts_errors.append('nested closed schema differs')
  encoded=json.dumps(runtime_facts_doc,sort_keys=True,separators=(',',':')).lower()
  if any(word in encoded for word in ('private-input-map','opaque_ref','data_dir','secret','token','credential')): runtime_facts_errors.append('unsafe private field present')
  runtime_facts_valid=not runtime_facts_errors and stat.S_IMODE(runtime_facts_path.stat().st_mode)==0o600 and runtime_facts_path.stat().st_uid==os.getuid()
runtime_expected_behavior=(runtime_facts_proc.returncode==1 and 'cost-input-required' in runtime_facts_proc.stderr and all(runtime_read_proof[k]['count']>0 and runtime_read_proof[k]['exit']==0 for k in ('nodes','instance','disk')) and runtime_facts_valid and runtime_deadline_same and runtime_facts_authority_same and runtime_private_same and not runtime_mutations)
def _runtime_facts_case(name):
 case_root=runroot/'runtime-facts-extra'/name; case_root.parent.mkdir(mode=0o700,exist_ok=True); shutil.copytree(seed_root,case_root)
 rec=case_root/'receipts'; private=case_root/'private'; obs_case=case_root/'observations'; art=case_root/'artifacts'; data=private/'data'
 node_path=obs_case/'response-00.json'; node_value=json.loads(node_path.read_text()); node_value['items'][0]['metadata'].setdefault('labels',{})['cloud.google.com/gke-nodepool']='acceptance-pool'; node_path.write_text(json.dumps(node_value,sort_keys=True,separators=(',',':'))+'\n'); node_path.chmod(0o600)
 for leaf in ('controller-cost-inputs.json','cost-observation.json','runtime-facts.json','pilot-deadline.json','pilot-run-receipt.json','pilot-verify-receipt.json'):
  (rec/leaf).unlink(missing_ok=True)
 mp=private/'private-input-map.json'; mv=json.loads(mp.read_text()); mv['trial-credentials']['data_dir']=str(data); mp.write_text(json.dumps(mv,sort_keys=True,separators=(',',':'))+'\n'); mp.chmod(0o600)
 rows=[]
 for argv,response_name in allowed:
  exact=list(argv)
  if exact[0]=='openssl': exact[-1]=str(data/'leaf')
  rows.append({'argv':exact,'response':str(obs_case/response_name)})
 cfg=runroot/('runtime-facts-'+name+'-allowed.json'); cfg.write_text(json.dumps(rows,separators=(',',':'))+'\n'); cfg.chmod(0o600)
 state=runroot/('runtime-facts-'+name+'-state'); state.mkdir(mode=0o700); (state/'files').mkdir(mode=0o700)
 log=runroot/('runtime-facts-'+name+'-calls.jsonl'); log.write_text('')
 case_env=env.copy(); case_env.pop('RUN_FAKE_MUTATION',None); case_env.update({'RUN_FAKE_LOG':str(log),'RUN_FAKE_ALLOWED':str(cfg),'RUN_FAKE_STATE':str(state),'RUN_FAKE_RECEIPT':str(rec),'SIFT_PILOT_PRIVATE_ROOT':str(private),'RUN_FAKE_FAILURES_JSON':'{}'})
 command=[str(entry_path),'run','--descriptor',str(case_root/'descriptor.json'),'--receipt-dir',str(rec),'--artifact-dir',str(art)]
 return {'name':name,'root':case_root,'receipts':rec,'private':private,'data':data,'observations':obs_case,'config':cfg,'state':state,'log':log,'env':case_env,'command':command}
def _runtime_facts_invoke(case):
 assert all(type(x) is str for x in case['command']) and case['command'][1:3]==['run','--descriptor']
 proc=subprocess.run(case['command'],capture_output=True,text=True,env=case['env'],timeout=60)
 rows=[json.loads(x) for x in case['log'].read_text().splitlines() if x]
 forbidden=[x for x in rows if (x['argv'][0]=='kubectl' and len(x['argv'])>1 and x['argv'][1] in ('create','apply','patch','delete','exec')) or (x['argv'][0]=='gcloud' and len(x['argv'])>1 and x['argv'][1] in ('create','delete','update','patch','set'))]
 return proc,rows,forbidden
runtime_python_path=shutil.which('python3',path=runtime_facts_env['PATH'])
runtime_python_probe=subprocess.check_output([runtime_python_path,'-c','import importlib.metadata,json,jsonschema,sys;print(json.dumps({"executable":sys.executable,"version":sys.version.split()[0],"jsonschema":importlib.metadata.version("jsonschema")}))'],text=True,env=runtime_facts_env)
runtime_python_main_probe=json.loads(runtime_python_probe)
assert runtime_python_main_probe['version']=='3.11.11' and runtime_python_main_probe['jsonschema']=='4.18.6'
runtime_driver_python={'executable':sys.executable,'version':sys.version.split()[0],'jsonschema':subprocess.check_output([sys.executable,'-c','import importlib.metadata;print(importlib.metadata.version("jsonschema"))'],text=True).strip()}
assert runtime_driver_python['version']=='3.11.11' and runtime_driver_python['jsonschema']=='4.18.6'
fresh=_runtime_facts_case('fresh-first')
fresh_fixture_response_sha256={k:hashlib.sha256((fresh['observations']/next(name for argv,name in allowed if argv==expected_argv)).read_bytes()).hexdigest() for k,expected_argv in runtime_expected_reads.items()}
fresh_auth_path=fresh['receipts']/'controller-runtime-authorization.json'; fresh_auth_raw=fresh_auth_path.read_bytes(); fresh_auth=json.loads(fresh_auth_raw); fresh_auth_sha=hashlib.sha256(fresh_auth_raw).hexdigest()
fresh_private_before=_runtime_private_digest(fresh['data']); fresh_deadline_path=fresh['receipts']/'pilot-deadline.json'; fresh_facts_path=fresh['receipts']/'runtime-facts.json'; fresh_cost_path=fresh['receipts']/'controller-cost-inputs.json'
fresh_private_map_path=fresh['private']/'private-input-map.json'; fresh_private_map_raw=fresh_private_map_path.read_bytes()
assert not fresh_deadline_path.exists() and not fresh_facts_path.exists() and not fresh_cost_path.exists()
fresh['env']['RUN_FAKE_TRACE_RUNTIME_FACTS']='1'
fresh_first_proc,fresh_first_calls,fresh_first_mutations=_runtime_facts_invoke(fresh)
fresh_deadline_raw=fresh_deadline_path.read_bytes() if fresh_deadline_path.is_file() else b''; fresh_deadline_doc=json.loads(fresh_deadline_raw) if fresh_deadline_raw else None
fresh_facts_raw=fresh_facts_path.read_bytes() if fresh_facts_path.is_file() else b''; fresh_facts_doc=json.loads(fresh_facts_raw) if fresh_facts_raw else None
fresh_trace=[x.get('runtime_facts_trace') for x in fresh_first_calls]
fresh_reads={k:{'argv':a,'count':sum(x['argv']==a for x in fresh_first_calls),'exit':next((x['returncode'] for x in fresh_first_calls if x['argv']==a),None),'stdout_sha256':next((x['stdout_sha256'] for x in fresh_first_calls if x['argv']==a),None)} for k,a in runtime_expected_reads.items()}
fresh_deadline_valid=bool(fresh_deadline_doc and fresh_deadline_doc['deadline_monotonic_ns']-fresh_deadline_doc['started_monotonic_ns']==5_400_000_000_000 and len(fresh_trace)==5 and all(x and x['deadline_present'] and not x['facts_present'] and not x['cost_present'] and x['deadline']==fresh_deadline_doc for x in fresh_trace) and fresh_deadline_doc['started_monotonic_ns']<=fresh_first_calls[0]['monotonic_ns']<fresh_deadline_doc['deadline_monotonic_ns'])
fresh_facts_errors=[]
if isinstance(fresh_facts_doc,dict):
 fresh_expected=dict(expected); fresh_expected['deadline']={'started_monotonic_ns':fresh_deadline_doc['started_monotonic_ns'],'deadline_monotonic_ns':fresh_deadline_doc['deadline_monotonic_ns']}
 fresh_expected['response_sha256']=fresh_fixture_response_sha256
 if set(fresh_facts_doc)!=expected_top: fresh_facts_errors.append('top-level closed schema differs')
 for k,v in fresh_expected.items():
  if k!='schema' and fresh_facts_doc.get(k)!=v: fresh_facts_errors.append(k+' binding differs')
 if fresh_facts_doc.get('schema')!='faberline.aw.sift-pilot.runtime-facts.v1' or set(fresh_facts_doc.get('node',{}))!={'name','uid','allocatable'} or set(fresh_facts_doc.get('boot_disk',{}))!={'type','gib'} or set(fresh_facts_doc.get('deadline',{}))!={'started_monotonic_ns','deadline_monotonic_ns'} or set(fresh_facts_doc.get('response_sha256',{}))!={'nodes','pods','cluster','instance','disk'}: fresh_facts_errors.append('nested schema differs')
 fresh_observed=fresh_facts_doc.get('observed_at'); import re
 if not isinstance(fresh_observed,str) or not re.fullmatch(r'\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ',fresh_observed): fresh_facts_errors.append('observed_at invalid')
 if stat.S_IMODE(fresh_facts_path.stat().st_mode)!=0o600 or fresh_facts_path.stat().st_uid!=os.getuid(): fresh_facts_errors.append('runtime facts mode or owner invalid')
fresh_facts_valid=bool(fresh_facts_doc and not fresh_facts_errors)
fresh_private_after=_runtime_private_digest(fresh['data']); fresh_auth_same=fresh_auth_path.read_bytes()==fresh_auth_raw; fresh_map_same=fresh_private_map_path.read_bytes()==fresh_private_map_raw
fresh_provider_matches_fixture=all(fresh_reads[k]['stdout_sha256']==fresh_fixture_response_sha256[k] for k in fresh_fixture_response_sha256)
fresh_first_passed=bool(fresh_first_proc.returncode==1 and 'cost-input-required' in fresh_first_proc.stderr and not fresh_cost_path.exists() and fresh_deadline_valid and fresh_facts_valid and fresh_provider_matches_fixture and len(fresh_first_calls)==5 and all(v['count']==1 and v['exit']==0 for v in fresh_reads.values()) and fresh_first_mutations==[] and fresh_auth_same and fresh_map_same and fresh_private_after==fresh_private_before and not (fresh['receipts']/'pilot-run-receipt.json').exists())
fresh_cost=json.loads((seed_root/'receipts'/'controller-cost-inputs.json').read_text()); fresh_cost.pop('observation_binding',None); fresh_cost['machine_type']=fresh_facts_doc['machine_type']; fresh_cost['boot_disk']=fresh_facts_doc['boot_disk']; fresh_cost_path.write_text(json.dumps(fresh_cost,sort_keys=True,separators=(',',':'))+'\n'); fresh_cost_path.chmod(0o600)
fresh_bound_deadline_raw=fresh_deadline_path.read_bytes(); fresh_bound_facts_raw=fresh_facts_path.read_bytes(); fresh_second_log=runroot/'runtime-facts-fresh-first-unbound-cost-calls.jsonl'; fresh_second_log.write_text(''); fresh_second_env=fresh['env'].copy(); fresh_second_env['RUN_FAKE_LOG']=str(fresh_second_log)
fresh_second_proc=subprocess.run(fresh['command'],capture_output=True,text=True,env=fresh_second_env,timeout=60); fresh_second_calls=[json.loads(x) for x in fresh_second_log.read_text().splitlines() if x]
fresh_second_mutations=[x for x in fresh_second_calls if (x['argv'][0]=='kubectl' and len(x['argv'])>1 and x['argv'][1] in ('create','apply','patch','delete','exec')) or (x['argv'][0]=='gcloud' and len(x['argv'])>1 and x['argv'][1] in ('create','delete','update','patch','set'))]
fresh_cost_observation_path=fresh['receipts']/'cost-observation.json'; fresh_cost_observation=json.loads(fresh_cost_observation_path.read_text()) if fresh_cost_observation_path.is_file() else None
fresh_deadline_projection={'started_monotonic_ns':fresh_deadline_doc['started_monotonic_ns'],'deadline_monotonic_ns':fresh_deadline_doc['deadline_monotonic_ns']}
fresh_cost_observation_deadline_matches=bool(fresh_cost_observation and fresh_cost_observation.get('schema')=='faberline.aw.sift-pilot.cost-observation.v1' and set(fresh_cost_observation.get('deadline',{}))=={'started_monotonic_ns','deadline_monotonic_ns'} and fresh_cost_observation.get('deadline')==fresh_deadline_projection)
fresh_second_provider_97=sum(1 for row in fresh_second_calls if row['returncode']==97)
fresh_cost_qualification=bool(fresh_first_passed and fresh_second_proc.returncode==1 and 'cost observation ready for controller review' in fresh_second_proc.stderr and fresh_cost_observation and fresh_cost_observation.get('status')=='ready' and len(fresh_second_calls)==19 and fresh_second_provider_97==0 and fresh_second_mutations==[] and fresh_deadline_path.read_bytes()==fresh_bound_deadline_raw and fresh_facts_path.read_bytes()==fresh_bound_facts_raw and fresh_cost_observation_deadline_matches and not (fresh['receipts']/'pilot-run-receipt.json').exists())
runtime_facts_extra_results=[]
def _finish_runtime_negative(case,expected_diagnostic,*,cost_shape=None,mutation=None):
 if cost_shape=='malformed':
  cost_path=case['receipts']/'controller-cost-inputs.json'; cost_path.write_text('{\n'); cost_path.chmod(0o600)
 elif cost_shape=='symlink':
  target=case['receipts']/'synthetic-cost-target.json'; target.write_bytes((seed_root/'receipts'/'controller-cost-inputs.json').read_bytes()); target.chmod(0o600); (case['receipts']/'controller-cost-inputs.json').symlink_to(target)
 elif cost_shape=='bad_mode':
  cost_path=case['receipts']/'controller-cost-inputs.json'; cost_value=json.loads((seed_root/'receipts'/'controller-cost-inputs.json').read_text()); cost_value.pop('observation_binding',None); cost_path.write_text(json.dumps(cost_value,sort_keys=True,separators=(',',':'))+'\n'); cost_path.chmod(0o644)
 if mutation=='wrong_node':
  node_path=case['observations']/'response-00.json'; node_value=json.loads(node_path.read_text()); node_value['items'][0]['metadata']['name']='synthetic-unapproved-node'; node_path.write_text(json.dumps(node_value,sort_keys=True,separators=(',',':'))+'\n')
 if mutation=='failed_disk':
  key=json.dumps(runtime_expected_reads['disk'],separators=(',',':')); case['env']['RUN_FAKE_FAILURES_JSON']=json.dumps({key:{'returncode':23,'stderr':'synthetic disk read failed'}},separators=(',',':'))
 if mutation=='unsafe_facts_symlink':
  sentinel=case['root']/'facts-sentinel.json'; sentinel.write_text('{"safe_synthetic_sentinel":true}\n'); sentinel.chmod(0o600); (case['receipts']/'runtime-facts.json').symlink_to(sentinel); case['sentinel']=sentinel; case['sentinel_raw']=sentinel.read_bytes()
 proc,calls,mutations=_runtime_facts_invoke(case); facts_path=case['receipts']/'runtime-facts.json'; facts_safe=facts_path.is_file() and not facts_path.is_symlink(); deadline_path=case['receipts']/'pilot-deadline.json'
 if cost_shape: prefix_ok=(len(calls)==0 and not deadline_path.exists() and not facts_path.exists())
 elif mutation=='unsafe_facts_symlink': prefix_ok=(len(calls)==0 and deadline_path.is_file() and facts_path.is_symlink() and case['sentinel'].read_bytes()==case['sentinel_raw'])
 elif mutation=='failed_disk': prefix_ok=(len(calls)==5 and calls[-1]['returncode']==23 and calls[-1]['argv']==runtime_expected_reads['disk'] and deadline_path.is_file() and not facts_safe)
 else: prefix_ok=(len(calls)==1 and calls[0]['argv']==runtime_expected_reads['nodes'] and deadline_path.is_file() and not facts_safe)
 passed=proc.returncode==1 and expected_diagnostic in proc.stderr and prefix_ok and mutations==[] and sum(1 for x in calls if x['returncode']==97)==0
 runtime_facts_extra_results.append({'name':case['name'],'method':'actual main CLI with finite synthetic PATH provider','cost_shape':cost_shape,'mutation':mutation,'exit':proc.returncode,'diagnostic':proc.stderr.strip(),'expected_guard':expected_diagnostic,'provider_call_count':len(calls),'call_prefix':[{'argv':x['argv'],'exit':x['returncode']} for x in calls],'ready_facts_written':facts_safe,'deadline_written':deadline_path.is_file(),'provider_97_count':sum(1 for x in calls if x['returncode']==97),'mutations':len(mutations),'passed':passed})
 return passed
for case_name,shape,diag in (('present_malformed_cost','malformed','invalid JSON'),('present_symlink_cost','symlink','authority or cost file must be regular'),('present_bad_mode_cost','bad_mode','authority or cost file ownership, mode, or size')):
 _finish_runtime_negative(_runtime_facts_case(case_name),diag,cost_shape=shape)
wrong_node_case=_runtime_facts_case('wrong_approved_node'); _finish_runtime_negative(wrong_node_case,'approved node readiness or capacity mismatch',mutation='wrong_node')
failed_disk_case=_runtime_facts_case('failed_disk_read'); _finish_runtime_negative(failed_disk_case,'runtime facts read failed: disk',mutation='failed_disk')
unsafe_facts_case=_runtime_facts_case('unsafe_facts_symlink'); _finish_runtime_negative(unsafe_facts_case,'runtime facts output path is unsafe',mutation='unsafe_facts_symlink')
runtime_facts_nodepool_results=[]
def _runtime_pool_case(name,*,pool_order='normal',mutation=None):
 case=_runtime_facts_case(name)
 node_path=case['observations']/'response-00.json'; node_value=json.loads(node_path.read_text()); node=node_value['items'][0]
 node['metadata'].setdefault('labels',{})['cloud.google.com/gke-nodepool']='acceptance-pool'
 cluster_path=case['observations']/'response-02.json'; cluster_value=json.loads(cluster_path.read_text())
 selected=next(pool for pool in cluster_value['nodePools'] if pool['name']=='acceptance-pool')
 extra=next(pool for pool in cluster_value['nodePools'] if pool['name']=='data-plane-pool')
 if pool_order=='two': cluster_value['nodePools']=[selected,extra]
 elif pool_order=='reversed': cluster_value['nodePools']=[extra,selected]
 elif pool_order=='one': cluster_value['nodePools']=[selected]
 if mutation=='wrong_uid': node['metadata']['uid']='synthetic-wrong-uid'
 elif mutation=='multi_node':
  duplicate=json.loads(json.dumps(node)); duplicate['metadata']['name']='synthetic-second-node'; duplicate['metadata']['uid']='synthetic-second-uid'; node_value['items'].append(duplicate)
 elif mutation=='wrong_pool': node['metadata']['labels']['cloud.google.com/gke-nodepool']='data-plane-pool'
 elif mutation=='wrong_mig_target':
  selected['instanceGroupUrls']=['https://www.googleapis.com/compute/v1/projects/other-project/zones/us-central1-a/instanceGroupManagers/wrong-group']
 elif mutation=='missing_mig': selected['instanceGroupUrls']=[]
 node_path.write_text(json.dumps(node_value,sort_keys=True,separators=(',',':'))+'\n'); node_path.chmod(0o600)
 cluster_path.write_text(json.dumps(cluster_value,sort_keys=True,separators=(',',':'))+'\n'); cluster_path.chmod(0o600)
 return case
runtime_nodepool_case_specs=[('two_configured_pools_one_live_selected_node','two',None,'cost-input-required',True),('reordered_pools_one_live_selected_node','reversed',None,'cost-input-required',True),('wrong_live_node_uid','one','wrong_uid','approved node readiness or capacity mismatch',False),('multiple_live_nodes','one','multi_node','node set is not sole approved node',False),('node_label_points_to_wrong_pool','one','wrong_pool','node pool selection mismatch',False),('selected_pool_group_targets_wrong_project_and_zone','one','wrong_mig_target','managed group identity invalid',False),('selected_pool_has_no_managed_group','one','missing_mig','managed group identity invalid',False)]
runtime_nodepool_cases=[(_runtime_pool_case(name,pool_order=order,mutation=mutation),name,guard,expected_pass) for name,order,mutation,guard,expected_pass in runtime_nodepool_case_specs]
for case,name,guard,expected_pass in runtime_nodepool_cases:
 assert all((case['observations']/response_name).is_file() for _,response_name in allowed) and all(type(arg) is str for arg in case['command'])
 pre_node=json.loads((case['observations']/'response-00.json').read_text()); pre_cluster=json.loads((case['observations']/'response-02.json').read_text())
 assert isinstance(pre_node.get('items'),list) and isinstance(pre_cluster.get('nodePools'),list)
 if name in ('two_configured_pools_one_live_selected_node','reordered_pools_one_live_selected_node'): assert len(pre_node['items'])==1 and len(pre_cluster['nodePools'])==2 and all(len(pool.get('instanceGroupUrls',[]))==1 for pool in pre_cluster['nodePools'])
 if name=='multiple_live_nodes': assert len(pre_node['items'])==2
 if name=='wrong_live_node_uid': assert pre_node['items'][0]['metadata']['uid']=='synthetic-wrong-uid'
 if name=='node_label_points_to_wrong_pool': assert pre_node['items'][0]['metadata']['labels']['cloud.google.com/gke-nodepool']=='data-plane-pool' and len(pre_cluster['nodePools'])==1
 if name=='selected_pool_group_targets_wrong_project_and_zone': assert '/projects/other-project/zones/us-central1-a/' in pre_cluster['nodePools'][0]['instanceGroupUrls'][0]
 if name=='selected_pool_has_no_managed_group': assert pre_cluster['nodePools'][0]['instanceGroupUrls']==[]
 assert stat.S_IMODE((case['observations']/'response-00.json').stat().st_mode)==0o600 and stat.S_IMODE((case['observations']/'response-02.json').stat().st_mode)==0o600
def _run_pool_case(case,name,expected_guard,expected_pass=False):
 auth_path=case['receipts']/'controller-runtime-authorization.json'; auth_raw=auth_path.read_bytes(); auth_doc=json.loads(auth_raw); private_before=_runtime_private_digest(case['data'])
 deadline_path=case['receipts']/'pilot-deadline.json'; cost_path=case['receipts']/'controller-cost-inputs.json'; receipt_path=case['receipts']/'pilot-run-receipt.json'
 assert not deadline_path.exists() and not cost_path.exists() and not receipt_path.exists()
 fixture_hashes={key:hashlib.sha256((case['observations']/next(name for argv,name in allowed if argv==expected_argv)).read_bytes()).hexdigest() for key,expected_argv in runtime_expected_reads.items()}
 proc,calls,mutations=_runtime_facts_invoke(case)
 facts=case['receipts']/'runtime-facts.json'; facts_written=facts.is_file() and not facts.is_symlink(); facts_doc=json.loads(facts.read_text()) if facts_written else None
 deadline_doc=json.loads(deadline_path.read_bytes()) if deadline_path.is_file() else None
 auth_unchanged=auth_path.read_bytes()==auth_raw; private_unchanged=_runtime_private_digest(case['data'])==private_before
 prefix_count={'two_configured_pools_one_live_selected_node':5,'reordered_pools_one_live_selected_node':5,'wrong_live_node_uid':1,'multiple_live_nodes':1,'node_label_points_to_wrong_pool':3,'selected_pool_group_targets_wrong_project_and_zone':3,'selected_pool_has_no_managed_group':3}[name]
 expected_prefix=list(runtime_expected_reads.values())[:prefix_count]
 calls_match_expected_prefix=len(calls)==prefix_count and all(x['argv']==argv and x['returncode']==0 for x,argv in zip(calls,expected_prefix))
 no_mutations=not mutations and sum(1 for x in calls if x['returncode']==97)==0 and auth_unchanged and private_unchanged and not receipt_path.exists()
 if expected_pass:
  facts_valid=bool(facts_doc and set(facts_doc)==expected_top and facts_doc.get('schema')=='faberline.aw.sift-pilot.runtime-facts.v1' and facts_doc.get('node',{}).get('name')==auth_doc['node']['name'] and facts_doc.get('node',{}).get('uid')==auth_doc['node']['uid'] and facts_doc.get('deadline',{}).get('deadline_monotonic_ns')-facts_doc.get('deadline',{}).get('started_monotonic_ns')==5_400_000_000_000 and facts_doc.get('response_sha256')==fixture_hashes and stat.S_IMODE(facts.stat().st_mode)==0o600)
  deadline_valid=bool(deadline_doc and deadline_doc.get('authorization_sha256')==hashlib.sha256(auth_raw).hexdigest() and deadline_doc.get('descriptor_sha256')==ds and deadline_doc.get('deadline_monotonic_ns')-deadline_doc.get('started_monotonic_ns')==5_400_000_000_000)
  guard_ok=proc.returncode==1 and 'cost-input-required' in proc.stderr and facts_written and facts_valid and deadline_valid and calls_match_expected_prefix and no_mutations and not cost_path.exists()
 else:
  facts_valid=not facts_written
  deadline_valid=True
  guard_ok=proc.returncode==1 and expected_guard in proc.stderr and not facts_written and calls_match_expected_prefix and no_mutations
 result={'name':name,'method':'actual run CLI with finite exact-argv synthetic provider','expected_behavior':'one live approved node selects its unique labeled pool independent of configured pool count/order' if expected_pass else 'reject invalid node/pool/MIG binding','expected_guard':expected_guard,'exit':proc.returncode,'diagnostic':proc.stderr.strip(),'provider_call_count':len(calls),'expected_provider_prefix_length':prefix_count,'provider_prefix_matches_expected_guard':calls_match_expected_prefix,'call_prefix':[{'argv':x['argv'],'exit':x['returncode'],'stdout_sha256':x['stdout_sha256']} for x in calls],'runtime_facts_written':facts_written,'runtime_facts_valid':facts_valid,'deadline_valid':deadline_valid,'authority_unchanged':auth_unchanged,'private_unchanged':private_unchanged,'create_runner_or_resource_mutations':len(mutations),'provider_97_count':sum(1 for x in calls if x['returncode']==97),'expected_behavior_passed':guard_ok,'production_red':not guard_ok}
 runtime_facts_nodepool_results.append(result)
 return result
for case,name,guard,expected_pass in runtime_nodepool_cases: _run_pool_case(case,name,guard,expected_pass)
runtime_facts_negative_passed=len(runtime_facts_extra_results)==6 and all(x['passed'] for x in runtime_facts_extra_results)
runtime_facts_nodepool_complete=all(x['expected_behavior_passed'] for x in runtime_facts_nodepool_results)
main_runtime_pipeline_passed=bool(main_handshake.get('actual_cli_runtime_facts_bootstrap',{}).get('facts_to_cost_main_pipeline_ready') is True and main_handshake.get('actual_cli_first_observation',{}).get('exit')==1 and 'cost observation ready for controller review' in main_handshake.get('actual_cli_first_observation',{}).get('stderr','') and main_handshake.get('actual_cli_bound_retry',{}).get('exit')==0 and main_handshake.get('same_deadline_file_identity') is True and runtime_positive and len(request_ids)==4 and safe_run_receipt is not None and safe_run_receipt.get('restart_chains')==2 and safe_run_receipt.get('container_restarts')==2)
runtime_facts_complete_passed=runtime_expected_behavior and fresh_first_passed and fresh_cost_qualification and runtime_facts_negative_passed and runtime_facts_nodepool_complete and main_runtime_pipeline_passed and runtime_python_main_probe['version']=='3.11.11' and runtime_python_main_probe['jsonschema']=='4.18.6'
runtime_red_proven=(runtime_facts_proc.returncode==1 and 'authority or cost file must be regular' in runtime_facts_proc.stderr and len(runtime_facts_calls)==0 and not runtime_facts_path.exists() and runtime_deadline_same and runtime_facts_authority_same and runtime_private_same and not runtime_mutations)
runtime_facts_report={'schema':'faberline.aw.sift-pilot.qa-runtime-facts-red-report.v1','assignment_sha256':'a37b1f3f06db55feb41abe8df00534ceb69ed44e952da9e08e3e36f4ae678db1','safety_command':'PYTHONDONTWRITEBYTECODE=1 bash acceptance/gcp/tests/sift_pilot_safety.sh','actual_main_exit':runtime_facts_proc.returncode,'actual_main_stderr':runtime_facts_proc.stderr.strip(),'expected_diagnostic':'cost-input-required','expected_behavior_passed':runtime_expected_behavior,'red_gap_proven':runtime_red_proven,'provider_call_count':len(runtime_facts_calls),'read_evidence':runtime_read_proof,'runtime_facts_exists':runtime_facts_path.is_file(),'runtime_facts_valid':runtime_facts_valid,'runtime_facts_errors':runtime_facts_errors,'deadline_interval_ns':runtime_facts_deadline_doc['deadline_monotonic_ns']-runtime_facts_deadline_doc['started_monotonic_ns'],'deadline_unchanged':runtime_deadline_same,'authority_sha256':runtime_authority_sha,'authority_unchanged':runtime_facts_authority_same,'private_file_count':runtime_private_before['count'],'private_total_bytes':runtime_private_before['bytes'],'private_sha256':runtime_private_before['sha256'],'private_unchanged':runtime_private_same,'create_runner_or_resource_mutations':len(runtime_mutations),'preserved_prior_matrices':True,'full_phase_acceptance':False,'failure_list':([] if runtime_expected_behavior else ['current run rejects absent cost file before approved reads and runtime-facts output'])}
runtime_binding={'schema':'faberline.aw.sift-pilot.qa-runtime-facts-red-binding.v1','assignment_sha256':'a37b1f3f06db55feb41abe8df00534ceb69ed44e952da9e08e3e36f4ae678db1','synthetic_only':True,'source_callbacks_executed':False,'cloud_calls':0,'runtime_facts_closed_schema':{'schema':'faberline.aw.sift-pilot.runtime-facts.v1','top_level':['schema','descriptor_sha256','authorization_sha256','target_sha256','observed_at','node','machine_type','boot_disk','deadline','response_sha256'],'node':['name','uid','allocatable'],'boot_disk':['type','gib'],'deadline':['started_monotonic_ns','deadline_monotonic_ns'],'response_sha256':['nodes','pods','cluster','instance','disk']},'call_prefix':runtime_facts_calls,'expected_safe_read_argv':runtime_expected_reads,'result':runtime_facts_report,'authority_before_sha256':runtime_authority_sha,'authority_after_sha256':hashlib.sha256(runtime_facts_authority.read_bytes()).hexdigest(),'private_before':runtime_private_before,'private_after':runtime_private_after,'deadline_before_sha256':hashlib.sha256(runtime_facts_deadline_raw).hexdigest(),'deadline_after_sha256':hashlib.sha256(runtime_deadline_after).hexdigest()}
runtime_binding_path=pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-runtime-facts-red-binding.json'); runtime_binding_bytes=(json.dumps(runtime_binding,sort_keys=True,separators=(',',':'))+'\n').encode(); runtime_binding_path.write_bytes(runtime_binding_bytes); runtime_binding_path.chmod(0o600)
runtime_report_path=pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-runtime-facts-red-report.json'); runtime_facts_report['provider_binding_path']=str(runtime_binding_path); runtime_facts_report['provider_binding_sha256']=hashlib.sha256(runtime_binding_bytes).hexdigest(); runtime_facts_report['safety_sha256']=hashlib.sha256(pathlib.Path('/Users/chrischeng/faberlines/aw/.claude/worktrees/aw-sift-pilot-local-v1/acceptance/gcp/tests/sift_pilot_safety.sh').read_bytes()).hexdigest(); runtime_facts_report['owned_path_only']='acceptance/gcp/tests/sift_pilot_safety.sh'
runtime_report_path.write_text(json.dumps(runtime_facts_report,sort_keys=True,separators=(',',':'))+'\n'); runtime_report_path.chmod(0o600)
assert runtime_report_path.stat().st_size<=16384 and len(runtime_report_path.read_text().splitlines())<=100 and stat.S_IMODE(runtime_report_path.stat().st_mode)==0o600 and stat.S_IMODE(runtime_binding_path.stat().st_mode)==0o600
runtime_nested_proofs=[{'executable':x.get('python_executable'),'version':x.get('python_version')} for x in runtime_facts_calls+fresh_first_calls+fresh_second_calls]
runtime_python_provenance={'task_local_alias_dir':'/private/tmp/aw-sift-pilot-local/qa-runtime-facts-python311/bin','selected_python3':runtime_python_path,'outer_driver':runtime_driver_python,'main_launcher_probe':runtime_python_main_probe,'nested_provider_unique':sorted({json.dumps(x,sort_keys=True) for x in runtime_nested_proofs}),'main_launcher_inherits_same_path':runtime_python_main_probe['version']=='3.11.11' and runtime_python_main_probe['jsonschema']=='4.18.6'}
runtime_safety_path=pathlib.Path('acceptance/gcp/tests/sift_pilot_safety.sh').resolve()
runtime_source_sha256={'contract':hashlib.sha256(entry_path.with_name('sift-pilot-contract.py').read_bytes()).hexdigest(),'entry':hashlib.sha256(entry_path.read_bytes()).hexdigest(),'unit':hashlib.sha256(entry_path.with_name('test_sift_pilot_contract.py').read_bytes()).hexdigest(),'safety':hashlib.sha256(runtime_safety_path.read_bytes()).hexdigest()}
runtime_complete_binding={'schema':'faberline.aw.sift-pilot.qa-runtime-facts-complete-binding.v1','source_sha256':runtime_source_sha256,'synthetic_only':True,'source_callbacks_executed':False,'actual_cli_cases':{'preexisting_deadline_absent_cost':{'exit':runtime_facts_proc.returncode,'stderr':runtime_facts_proc.stderr.strip(),'calls':runtime_facts_calls,'read_proof':runtime_read_proof,'facts_valid':runtime_facts_valid,'deadline_unchanged':runtime_deadline_same,'authority_unchanged':runtime_facts_authority_same,'private_unchanged':runtime_private_same,'mutations':len(runtime_mutations)},'fresh_first':{'deadline_absent_before_invocation':True,'cost_absent_before_invocation':True,'exit':fresh_first_proc.returncode,'stderr':fresh_first_proc.stderr.strip(),'call_trace':fresh_first_calls,'deadline':fresh_deadline_doc,'deadline_written_before_reads':fresh_deadline_valid,'facts':fresh_facts_doc,'facts_valid':fresh_facts_valid,'facts_errors':fresh_facts_errors,'fixture_response_sha256_before_invocation':fresh_fixture_response_sha256,'provider_response_hashes_match_fixture':fresh_provider_matches_fixture,'read_proof':fresh_reads,'authority_unchanged':fresh_auth_same,'private_before':fresh_private_before,'private_after':fresh_private_after,'private_unchanged':fresh_private_after==fresh_private_before,'private_map_unchanged':fresh_map_same,'mutations':len(fresh_first_mutations),'passed':fresh_first_passed},'same_deadline_unbound_cost_qualification':{'exit':fresh_second_proc.returncode,'stderr':fresh_second_proc.stderr.strip(),'provider_call_count':len(fresh_second_calls),'provider_97_count':fresh_second_provider_97,'call_prefix':[{'argv':x['argv'],'exit':x['returncode']} for x in fresh_second_calls],'cost_inputs_derived_from_facts':fresh_cost.get('machine_type')==fresh_facts_doc.get('machine_type') and fresh_cost.get('boot_disk')==fresh_facts_doc.get('boot_disk'),'observation_binding_absent':'observation_binding' not in fresh_cost,'observation_status':fresh_cost_observation.get('status') if fresh_cost_observation else None,'observation_forecast_cents':fresh_cost_observation.get('forecast',{}).get('total_cents') if fresh_cost_observation else None,'observation_deadline_matches_original_scalar_pair':fresh_cost_observation_deadline_matches,'deadline_unchanged':fresh_deadline_path.read_bytes()==fresh_bound_deadline_raw,'facts_unchanged':fresh_facts_path.read_bytes()==fresh_bound_facts_raw,'run_receipt_exists':(fresh['receipts']/'pilot-run-receipt.json').exists(),'mutations':len(fresh_second_mutations),'passed':fresh_cost_qualification}},'actual_cli_negative_controls':runtime_facts_extra_results,'negative_controls_passed':runtime_facts_negative_passed,'python_provenance':runtime_python_provenance}
runtime_complete_binding_path=pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-runtime-facts-complete-binding.json'); runtime_complete_binding_bytes=(json.dumps(runtime_complete_binding,sort_keys=True,separators=(',',':'))+'\n').encode(); runtime_complete_binding_path.write_bytes(runtime_complete_binding_bytes); runtime_complete_binding_path.chmod(0o600)
runtime_complete_report={'schema':'faberline.aw.sift-pilot.qa-runtime-facts-complete-report.v1','safety_command':'PATH=/private/tmp/aw-sift-pilot-local/qa-runtime-facts-python311/bin:/opt/homebrew/bin:/usr/bin:/bin PYTHONDONTWRITEBYTECODE=1 bash acceptance/gcp/tests/sift_pilot_safety.sh','counter_correction':'Added runtime bootstrap contributes one failure only when its complete case set fails; a passing case does not subtract from the seeded counter.','preexisting_deadline_absent_cost_passed':runtime_expected_behavior,'fresh_first_passed':fresh_first_passed,'unbound_cost_qualification_passed':fresh_cost_qualification,'fresh_cost_observation_deadline_matches_original_scalar_pair':fresh_cost_observation_deadline_matches,'negative_controls_expected':6,'negative_controls_counted':sum(1 for x in runtime_facts_extra_results if x['passed']),'negative_controls_unexecuted':0,'negative_controls_passed':runtime_facts_negative_passed,'python_provenance':runtime_python_provenance,'runtime_facts_schema':'faberline.aw.sift-pilot.runtime-facts.v1','original_deadline_ns':5_400_000_000_000,'fresh_deadline_persisted_before_first_read':fresh_deadline_valid,'fresh_cost_input_from_facts':fresh_cost.get('machine_type')==fresh_facts_doc.get('machine_type') and fresh_cost.get('boot_disk')==fresh_facts_doc.get('boot_disk'),'fresh_cost_observation_status':fresh_cost_observation.get('status') if fresh_cost_observation else None,'fresh_create_runner_mutations':len(fresh_first_mutations)+len(fresh_second_mutations),'owned_product_paths':['acceptance/gcp/tests/sift_pilot_safety.sh'],'full_phase_acceptance':False,'provider_binding_path':str(runtime_complete_binding_path),'failure_list':[] if runtime_facts_complete_passed else ['runtime-facts bootstrap, fresh-first qualification, or a required safe failure control did not pass']}
runtime_complete_report['provider_binding_sha256']=hashlib.sha256(runtime_complete_binding_bytes).hexdigest(); runtime_complete_report['safety_sha256']=hashlib.sha256(runtime_safety_path.read_bytes()).hexdigest(); runtime_complete_report['source_sha256']=runtime_source_sha256
runtime_complete_report_path=pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-runtime-facts-complete-report.json'); runtime_complete_report_path.write_text(json.dumps(runtime_complete_report,sort_keys=True,separators=(',',':'))+'\n'); runtime_complete_report_path.chmod(0o600)
assert runtime_complete_binding_path.stat().st_mode&0o777==0o600 and runtime_complete_report_path.stat().st_mode&0o777==0o600 and runtime_complete_report_path.stat().st_size<=16384 and len(runtime_complete_report_path.read_text().splitlines())<=100
print('runtime facts absent-cost main exit:',runtime_facts_proc.returncode,'diagnostic:',runtime_facts_proc.stderr.strip(),'provider reads:',len(runtime_facts_calls),'facts:',runtime_facts_path.is_file(),'red proven:',runtime_red_proven)
print('runtime facts fresh-first exit:',fresh_first_proc.returncode,'diagnostic:',fresh_first_proc.stderr.strip(),'reads:',len(fresh_first_calls),'facts:',fresh_facts_valid,'same-deadline cost qualification:',fresh_cost_qualification,'negative controls:',sum(1 for x in runtime_facts_extra_results if x['passed']),'/',len(runtime_facts_extra_results),'Python:',runtime_python_main_probe)
print('cleanup actual main exit:',cleanup_proc.returncode,'guard:',cleanup_proc.stderr.strip(),'prior controls:',cleanup_report['cleanup_controls_counted'],'new controls:',failure_report['failure_controls_counted'],'new failures:',failure_control_failures,'report:',failure_report_path)
runtime_nodepool_output_paths=[pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-nodepool-portable-complete-report.json'),pathlib.Path('/private/tmp/aw-sift-pilot-local/qa-nodepool-portable-complete-binding.json')]
runtime_nodepool_source_hashes=runtime_source_sha256
runtime_nodepool_expected={'two_configured_pools_one_live_selected_node':True,'reordered_pools_one_live_selected_node':True,'wrong_live_node_uid':True,'multiple_live_nodes':True,'node_label_points_to_wrong_pool':True,'selected_pool_group_targets_wrong_project_and_zone':True,'selected_pool_has_no_managed_group':True}
runtime_nodepool_binding={'schema':'faberline.aw.sift-pilot.qa-nodepool-portable-complete-binding.v1','source_sha256':runtime_nodepool_source_hashes,'synthetic_only':True,'source_callbacks_executed':False,'cloud_calls':0,'python_provenance':runtime_python_provenance,'pool_selection_rule':'match fresh sole live approved Node label to exactly one configured pool; validate its project/zone MIG and query that named group','pool_cases':runtime_facts_nodepool_results,'prior_runtime_facts_cases':{'absent_cost':runtime_expected_behavior,'fresh_first':fresh_first_passed,'same_deadline_cost_qualification':fresh_cost_qualification,'negative_controls':runtime_facts_extra_results},'facts_to_cost_bound_run_pipeline':{'bootstrap':main_handshake.get('actual_cli_runtime_facts_bootstrap'),'unbound_observation':main_handshake.get('actual_cli_first_observation'),'bound_retry':main_handshake.get('actual_cli_bound_retry'),'actual_run_positive':runtime_positive,'admission_reads':len(admission_calls),'source_ack_count':len([x for x in source_events if x.get('event')=='source_ack_matched']),'restart_transitions':transitions,'run_receipt':safe_run_receipt,'deadline':deadline,'passed':main_runtime_pipeline_passed},'complete_current_stage':runtime_facts_complete_passed,'full_phase_acceptance':False}
runtime_nodepool_binding_path=runtime_nodepool_output_paths[1]; runtime_nodepool_binding_bytes=(json.dumps(runtime_nodepool_binding,sort_keys=True,separators=(',',':'))+'\n').encode(); runtime_nodepool_binding_path.write_bytes(runtime_nodepool_binding_bytes); runtime_nodepool_binding_path.chmod(0o600)
runtime_nodepool_report={'schema':'faberline.aw.sift-pilot.qa-nodepool-portable-complete-report.v1','source_sha256':runtime_nodepool_source_hashes,'owned_product_paths':['acceptance/gcp/tests/sift_pilot_safety.sh'],'pool_cases_expected':7,'pool_cases_executed':len(runtime_facts_nodepool_results),'pool_expectations':runtime_nodepool_expected,'pool_case_failures':[x['name'] for x in runtime_facts_nodepool_results if not x['expected_behavior_passed']],'wrong_label_prefix_reads':3,'facts_to_cost_bound_two_pool_run_passed':main_runtime_pipeline_passed,'ordinary_python31111_jsonschema4186':runtime_python_main_probe['version']=='3.11.11' and runtime_python_main_probe['jsonschema']=='4.18.6','full_phase_acceptance':False,'failure_list':[x['name'] for x in runtime_facts_nodepool_results if not x['expected_behavior_passed']]+([] if main_runtime_pipeline_passed else ['facts to cost observation to bound actual run pipeline'])}
runtime_nodepool_report_path=runtime_nodepool_output_paths[0]; runtime_nodepool_report['provider_binding_path']=str(runtime_nodepool_binding_path); runtime_nodepool_report['provider_binding_sha256']=hashlib.sha256(runtime_nodepool_binding_bytes).hexdigest(); runtime_nodepool_report['safety_sha256']=runtime_nodepool_source_hashes['safety']; runtime_nodepool_report_path.write_text(json.dumps(runtime_nodepool_report,sort_keys=True,separators=(',',':'))+'\n'); runtime_nodepool_report_path.chmod(0o600)
assert runtime_nodepool_binding_path.stat().st_size < 16*1024*1024 and len(runtime_nodepool_report_path.read_text().splitlines())<=100 and runtime_nodepool_report_path.stat().st_size<=16384 and stat.S_IMODE(runtime_nodepool_report_path.stat().st_mode)==0o600 and stat.S_IMODE(runtime_nodepool_binding_path.stat().st_mode)==0o600
print('runtime-facts nodepool cases:',len(runtime_facts_nodepool_results),'failures:',runtime_nodepool_report['failure_list'],'report:',runtime_nodepool_report_path)
PYRUN
if [ "$(python3 -c 'import json; print(json.load(open("/private/tmp/aw-sift-pilot-local/qa-run-source-runtime-report.json")).get("actual_run_restart_acceptance",False))')" = "True" ]; then fail=$((fail-1)); fi
if [ "$(python3 -c 'import json; p="/private/tmp/aw-sift-pilot-local/qa-cost-compatible-runtime-report.json"; d=json.load(open(p)); ok=(d.get("actual_run_positive_passed") is True and d.get("runtime_controls_counted")==14 and d.get("runtime_controls_expected")==14 and not d.get("runtime_controls_unexecuted") and d.get("runtime_image_negative_controls_counted")==3 and d.get("runtime_image_negative_controls_expected")==3 and len(d.get("approved_runtime_image_positives",[]))==2 and d.get("registry_controls_counted")==2 and d.get("registry_controls_expected")==2 and d.get("cost_observation_first_passed") is True and d.get("cost_observation_bound_retry_passed") is True and d.get("cost_matrix_counted")==14 and d.get("cost_matrix_expected")==14 and not d.get("cost_matrix_unexecuted") and __import__("os").path.getsize(p)<=16384); print(ok)')" != "True" ]; then fail=$((fail+1)); fi
fail=$((fail+$(python3 -c 'import json; print(json.load(open("/private/tmp/aw-sift-pilot-local/qa-admission-canonical-path-report.json"))["admission_stage_failures"])')))
fail=$((fail+$(python3 -c 'import json; print(sum(1 for c in json.load(open("/private/tmp/aw-sift-pilot-local/qa-stdio-v2-render-report.json"))["actual_cases"] if not c["case_passed"]))'))) 
if [ "$(python3 -c 'import json,os,stat; p="/private/tmp/aw-sift-pilot-local/qa-archive-expiry-causal-report.json"; d=json.load(open(p)); ok=(os.path.getsize(p)<=16384 and len(open(p).read().splitlines())<=100 and stat.S_IMODE(os.stat(p).st_mode)==0o600 and d.get("actual_main_verify_positive_passed") is True and d.get("archive_groups_expected")==11 and d.get("archive_verifier_controls_counted")==36 and d.get("archive_verifier_controls_expected")==36 and d.get("archive_verifier_controls_unexecuted")==0 and d.get("expiry_clock_control_passed") is True and not d.get("failure_list") and d.get("cleanup_positive_still_missing") is True and d.get("full_phase_acceptance") is False); print(ok)')" != "True" ]; then fail=$((fail+1)); fi
if [ "$(python3 -c 'import json; d=json.load(open("/private/tmp/aw-sift-pilot-local/qa-archive-expiry-causal-report.json")); print(d.get("actual_main_verify_positive_passed") is True and d.get("archive_verifier_controls_counted")==36 and d.get("archive_verifier_controls_expected")==36 and d.get("expiry_clock_control_passed") is True and not d.get("failure_list"))')" = "True" ]; then fail=$((fail-1)); fi
if [ "$(python3 -c 'import json,os,stat; p="/private/tmp/aw-sift-pilot-local/qa-owned-cleanup-final-report.json"; d=json.load(open(p)); ok=(os.path.getsize(p)<=16384 and len(open(p).read().splitlines())<=100 and stat.S_IMODE(os.stat(p).st_mode)==0o600 and d.get("cleanup_positive_passed") is True and d.get("cleanup_controls_counted")==d.get("cleanup_controls_expected")==26 and d.get("cleanup_controls_unexecuted")==0 and d.get("raw_delete_stdin_proven") is True and d.get("exact_not_found_and_receipt") is True and d.get("final_inventory_proves_exact_absence") is True and d.get("terminal_receipt_valid") is True and d.get("unrelated_rows_preserved") is True and d.get("unlisted_fake_argv_count")==0 and not d.get("failure_list")); print(ok)')" = "True" ]; then fail=$((fail-1)); else fail=$((fail+1)); fi
if [ "$(python3 -c 'import json,os,stat; p="/private/tmp/aw-sift-pilot-local/qa-cleanup-failure-proof-report.json"; d=json.load(open(p)); ok=(os.path.getsize(p)<=16384 and len(open(p).read().splitlines())<=100 and stat.S_IMODE(os.stat(p).st_mode)==0o600 and d.get("prior_cleanup_positive_passed") is True and d.get("prior_cleanup_controls_counted")==d.get("prior_cleanup_controls_expected")==26 and d.get("failure_controls_counted")==d.get("failure_controls_expected")==8 and d.get("failure_controls_executed")==8 and not d.get("failure_control_failures") and not d.get("failure_list") and all(not x.get("terminal_receipt_exists") and x.get("namespace_absent") and x.get("unrelated_rows_preserved") for x in d.get("failure_control_results",[]))); print(ok)')" = "True" ]; then :; else fail=$((fail+1)); fi
if [ "$(python3 -c 'import json,os,stat; p="/private/tmp/aw-sift-pilot-local/qa-runtime-facts-complete-report.json"; d=json.load(open(p)); print(os.path.getsize(p)<=16384 and len(open(p).read().splitlines())<=100 and stat.S_IMODE(os.stat(p).st_mode)==0o600 and not d.get("failure_list") and d.get("preexisting_deadline_absent_cost_passed") is True and d.get("fresh_first_passed") is True and d.get("unbound_cost_qualification_passed") is True and d.get("negative_controls_counted")==d.get("negative_controls_expected")==6 and d.get("negative_controls_unexecuted")==0 and d.get("python_provenance",{}).get("main_launcher_inherits_same_path") is True)')" != "True" ]; then fail=$((fail+1)); fi
[ "$fail" -eq 0 ] && echo "sift pilot safety: pass" || echo "sift pilot safety: $fail failures"; exit "$fail"
