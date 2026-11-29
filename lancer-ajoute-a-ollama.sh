cat << 'EOF' > ~/lancer_nexus_ollama.sh
#!/usr/bin/env bash
set -e
BOLD="\033[1m"; GREEN="\033[0;32m"; CYAN="\033[0;36m"; RED="\033[0;31m"; NC="\033[0m"
NOM="nexus-1-2-3b-instruct-agent"
BASE_MODEL="EntropyYue/chatglm3"
TARGET_DIR="$HOME/$NOM"

echo -e "${CYAN}${BOLD}=== 🚀 INSTALLATION & DÉMARRAGE : ${NOM} ===${NC}"
echo -e "\n${BOLD}[1/5] Prérequis...${NC}"
MISSING=()
for p in curl unzip python3; do dpkg -s "$p" >/dev/null 2>&1 || MISSING+=("$p"); done
[ ${#MISSING[@]} -gt 0 ] && sudo apt-get update -y && sudo apt-get install -y "${MISSING[@]}"

echo -e "\n${BOLD}[2/5] Archive de l'agent...${NC}"
ZIP_PATH=$(find "$HOME/Desktop" "$HOME/Bureau" "$HOME/Téléchargements" "$HOME/Downloads" "$HOME" -maxdepth 2 -name "${NOM}.zip" 2>/dev/null | head -n 1)
if [ -z "$ZIP_PATH" ]; then
  if [ -f "$TARGET_DIR/agent_config.json" ]; then
    echo -e "${GREEN}Dossier $TARGET_DIR déjà extrait et prêt.${NC}"
  else
    echo -e "${RED}${NOM}.zip introuvable.${NC}"; exit 1
  fi
else
  echo -e "${CYAN}Trouvée : ${ZIP_PATH}${NC}"
  mkdir -p "$TARGET_DIR"; unzip -o -q "$ZIP_PATH" -d "$TARGET_DIR"
  SUB=$(dirname "$(find "$TARGET_DIR" -name agent_config.json | head -n 1)")
  [ "$SUB" != "$TARGET_DIR" ] && [ -d "$SUB" ] && cp -a "$SUB"/. "$TARGET_DIR"/
fi
for f in agent_config.json skills.json; do [ -f "$TARGET_DIR/$f" ] || { echo -e "${RED}$f absent.${NC}"; exit 1; }; done
echo -e "${GREEN}✓ Agent extrait dans $TARGET_DIR${NC}"

echo -e "\n${BOLD}[3/5] Ollama...${NC}"
command -v ollama >/dev/null 2>&1 || curl -fsSL https://ollama.com/install.sh | sh
if ! curl -s http://127.0.0.1:11434/api/tags >/dev/null 2>&1; then
  if systemctl list-unit-files 2>/dev/null | grep -q ollama; then sudo systemctl start ollama; else nohup ollama serve >/tmp/ollama.log 2>&1 & fi
  for i in $(seq 1 30); do curl -s http://127.0.0.1:11434/api/tags >/dev/null 2>&1 && break; sleep 1; done
fi
curl -s http://127.0.0.1:11434/api/tags >/dev/null 2>&1 || { echo -e "${RED}Ollama ne répond pas (port 11434).${NC}"; exit 1; }
echo -e "${GREEN}✓ Ollama actif${NC}"

echo -e "\n${BOLD}[4/5] Création du modèle '${NOM}'...${NC}"
ollama pull "$BASE_MODEL"
python3 - "$TARGET_DIR" "$BASE_MODEL" "$NOM" <<'PY'
import json, pathlib, sys
d = pathlib.Path(sys.argv[1]); base, nom = sys.argv[2], sys.argv[3]
cfg = json.loads((d/"agent_config.json").read_text(encoding="utf-8"))
skills = json.loads((d/"skills.json").read_text(encoding="utf-8"))
def find(o, keys):
    if isinstance(o, dict):
        for k, v in o.items():
            if k.lower() in keys and isinstance(v, str) and v.strip(): return v
            r = find(v, keys)
            if r: return r
    elif isinstance(o, list):
        for v in o:
            r = find(v, keys)
            if r: return r
system = find(cfg, {"system","system_prompt","prompt","persona","instructions","agent.system"}) or \
    f"Tu es {nom}, un agent de programmation. Réponds en français."
if isinstance(skills, dict): skills = skills.get("skills", skills)
if isinstance(skills, dict): noms = list(skills.keys())
else: noms = [s.get("name", str(s)) if isinstance(s, dict) else str(s) for s in skills]
if not noms and "agent.skills" in cfg: noms = cfg["agent.skills"]
if noms: system += "\n\nCompétences de l'agent : " + ", ".join(noms) + "."
system = system.replace('"""', "'''")
(d/"Modelfile").write_text(f'FROM {base}\nPARAMETER temperature 0.2\nPARAMETER num_ctx 8192\nPARAMETER repeat_penalty 1.1\n\nSYSTEM """{system}"""\n', encoding="utf-8")
print("Modelfile écrit avec", len(noms), "compétences de skills.json")
PY
ollama create "$NOM" -f "$TARGET_DIR/Modelfile"
echo -e "${GREEN}✓ Modèle '${NOM}' enregistré${NC}"
ollama list

echo -e "\n${BOLD}[5/5] Démarrage de ${NOM}...${NC}"
exec ollama run "$NOM"
EOF
chmod +x ~/lancer_nexus_ollama.sh
~/lancer_nexus_ollama.sh
