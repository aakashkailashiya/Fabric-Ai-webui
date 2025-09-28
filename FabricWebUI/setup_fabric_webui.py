# setup_fabric_webui.py
import os
import subprocess
import sys

# 1️⃣ Install Python packages
subprocess.run([sys.executable, "-m", "pip", "install", "--upgrade", "pip"])
subprocess.run([sys.executable, "-m", "pip", "install", "flask", "requests"])

# 2️⃣ Install Fabric AI
os.system('powershell -Command "iwr -useb https://raw.githubusercontent.com/danielmiessler/fabric/main/scripts/installer/install.ps1 | iex"')

# 3️⃣ Configure Fabric AI
os.system('fabric --setup --yes --default-vendor 12 --default-model "google/gemma-3-12b" --lm-studio-url "http://127.0.0.1:1234/v1" --language "hi" --patterns --strategies')

# 4️⃣ Create Flask Web UI
webDir = os.path.join(os.getcwd(), "FabricWebUI")
templatesDir = os.path.join(webDir, "templates")
os.makedirs(templatesDir, exist_ok=True)

# 5️⃣ Write Flask app.py
app_py = '''from flask import Flask, render_template, request, jsonify
import requests
app = Flask(__name__)
LM_STUDIO_URL = "http://127.0.0.1:1234/v1"
@app.route("/")
def home():
    return render_template("index.html")
@app.route("/ask", methods=["POST"])
def ask():
    user_input = request.form["user_input"]
    payload = {"prompt": user_input,"model":"google/gemma-3-12b","max_tokens":200}
    response = requests.post(f"{LM_STUDIO_URL}/completions", json=payload)
    data = response.json()
    answer = data.get("choices", [{}])[0].get("text","No response")
    return jsonify({"answer": answer})
if __name__ == "__main__":
    import webbrowser
    webbrowser.open("http://127.0.0.1:5000")
    app.run(debug=False)
'''
with open(os.path.join(webDir, "app.py"), "w", encoding="utf-8") as f:
    f.write(app_py)

# 6️⃣ Write index.html
index_html = '''<!DOCTYPE html>
<html lang="hi">
<head>
<meta charset="UTF-8">
<title>Fabric AI Web UI</title>
<style>
body { font-family: Arial; padding: 20px; background: #f5f5f5; }
#chat { width: 100%; max-width: 600px; margin: auto; }
.message { background: #fff; padding: 10px; margin: 5px 0; border-radius: 5px; }
input[type=text] { width: 80%; padding: 10px; }
button { padding: 10px; }
</style>
</head>
<body>
<div id="chat">
    <div id="messages"></div>
    <input type="text" id="user_input" placeholder="Type your question..." />
    <button onclick="send()">Send</button>
</div>
<script>
function send() {
    let input = document.getElementById("user_input").value;
    if (!input) return;
    let messagesDiv = document.getElementById("messages");
    messagesDiv.innerHTML += `<div class="message"><b>You:</b> ${input}</div>`;
    fetch("/ask", {method:"POST", headers:{"Content-Type":"application/x-www-form-urlencoded"},body:"user_input="+encodeURIComponent(input)})
    .then(res=>res.json())
    .then(data=>{messagesDiv.innerHTML += `<div class="message"><b>AI:</b> ${data.answer}</div>`;document.getElementById("user_input").value="";messagesDiv.scrollTop=messagesDiv.scrollHeight;});
}
</script>
</body>
</html>'''
with open(os.path.join(templatesDir, "index.html"), "w", encoding="utf-8") as f:
    f.write(index_html)

print("\n✅ One-click setup complete! Double-click this exe to run Web UI automatically.")
