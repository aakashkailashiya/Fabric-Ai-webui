from flask import Flask, render_template, request, jsonify
from flask_cors import CORS
import requests
import re
import os
import json
import logging
from pathlib import Path
from dotenv import load_dotenv

# Load environment variables
load_dotenv()

app = Flask(__name__)
CORS(app)  # Enable CORS for cross-origin requests

# Configure logging
logging.basicConfig(level=logging.INFO, format='%(asctime)s - %(levelname)s - %(message)s')
logger = logging.getLogger(__name__)

# Configuration
LM_STUDIO_URL = os.getenv("LM_STUDIO_URL", "http://127.0.0.1:1234/v1")
REQUEST_TIMEOUT = int(os.getenv("REQUEST_TIMEOUT", 30))
BASE_DIR = Path(__file__).resolve().parent.parent
PATTERNS_DIR = BASE_DIR / 'data' / 'patterns'
STRATEGIES_DIR = BASE_DIR / 'data' / 'strategies'

# Load all patterns from the data/patterns directory
def load_patterns():
    patterns = {}
    skip_dirs = ['pattern_explanations.md']
    
    try:
        if not PATTERNS_DIR.exists():
            logger.error(f"Patterns directory {PATTERNS_DIR} does not exist")
            return patterns

        for pattern_path in PATTERNS_DIR.iterdir():
            if pattern_path.name in skip_dirs or not pattern_path.is_dir():
                continue

            system_file = pattern_path / 'system.md'
            user_file = pattern_path / 'user.md'

            try:
                system_content = system_file.read_text(encoding='utf-8') if system_file.exists() else ""
                user_content = user_file.read_text(encoding='utf-8') if user_file.exists() else ""
                
                patterns[pattern_path.name] = {
                    "system": system_content,
                    "user": user_content
                }
            except Exception as e:
                logger.error(f"Error loading pattern {pattern_path.name}: {str(e)}")
    
    except Exception as e:
        logger.error(f"Error accessing patterns directory: {str(e)}")
    
    return patterns

# Load all strategies from the data/strategies directory
def load_strategies():
    strategies = {}
    
    try:
        if not STRATEGIES_DIR.exists():
            logger.error(f"Strategies directory {STRATEGIES_DIR} does not exist")
            return strategies

        for strategy_file in STRATEGIES_DIR.glob('*.json'):
            try:
                strategy_data = json.loads(strategy_file.read_text(encoding='utf-8'))
                strategies[strategy_file.stem] = strategy_data
            except Exception as e:
                logger.error(f"Error loading strategy {strategy_file.name}: {str(e)}")
    
    except Exception as e:
        logger.error(f"Error accessing strategies directory: {str(e)}")
    
    return strategies

# Load patterns and strategies
PATTERNS = load_patterns()
STRATEGIES = load_strategies()

def format_prompt(pattern, strategy, user_input):
    """Format the prompt based on the selected pattern and strategy"""
    if not user_input.strip():
        return None, "User input cannot be empty"

    if pattern and pattern in PATTERNS:
        system_prompt = PATTERNS[pattern]["system"]
        user_template = PATTERNS[pattern].get("user", "")
        
        # Apply strategy if provided
        strategy_prompt = STRATEGIES[strategy]["prompt"] if strategy and strategy in STRATEGIES else ""
        
        # Format user prompt
        user_prompt = user_template.replace("{{INPUT}}", user_input) if "{{INPUT}}" in user_template else user_input
        
        # Combine prompts
        combined_prompt = f"{system_prompt}\n\n{strategy_prompt}\n\n{user_prompt}" if strategy_prompt else f"{system_prompt}\n\n{user_prompt}"
        return combined_prompt, None
    
    return user_input, None

@app.route("/")
def home():
    return render_template("index.html")

@app.route("/ask", methods=["POST"])
def ask():
    try:
        user_input = request.form.get("user_input", "").strip()
        pattern = request.form.get("pattern")
        strategy = request.form.get("strategy")
        
        # Validate inputs
        if not user_input:
            logger.warning("Empty user input received")
            return jsonify({"error": "User input is required"}), 400
        
        # Format prompt
        formatted_prompt, error = format_prompt(pattern, strategy, user_input)
        if error:
            logger.warning(f"Prompt formatting error: {error}")
            return jsonify({"error": error}), 400

        payload = {
            "prompt": formatted_prompt,
            "model": os.getenv("AI_MODEL", "google/gemma-3-12b"),
            "max_tokens": int(os.getenv("MAX_TOKENS", 1000)),
            "temperature": float(os.getenv("TEMPERATURE", 0.7)),
            "stop": ["###", "```"]
        }
        
        logger.info(f"Sending request to AI service with payload: {payload}")
        response = requests.post(f"{LM_STUDIO_URL}/completions", json=payload, timeout=REQUEST_TIMEOUT)
        response.raise_for_status()
        data = response.json()
        
        answer = data.get("choices", [{}])[0].get("text", "No response generated").strip()
        answer = re.sub(r'^.*?:', '', answer).strip()  # Clean response
        
        logger.info("Successfully received response from AI service")
        return jsonify({"answer": answer})
    
    except requests.exceptions.RequestException as e:
        logger.error(f"Error connecting to AI service: {str(e)}")
        return jsonify({"error": f"Failed to connect to AI service: {str(e)}"}), 500
    except (KeyError, ValueError) as e:
        logger.error(f"Error parsing AI response: {str(e)}")
        return jsonify({"error": f"Invalid response from AI service: {str(e)}"}), 500
    except Exception as e:
        logger.error(f"Unexpected error: {str(e)}")
        return jsonify({"error": "An unexpected error occurred"}), 500

@app.route("/patterns")
def get_patterns():
    """Return a list of all available patterns"""
    pattern_list = []
    
    for pattern_name, pattern_data in PATTERNS.items():
        system_prompt = pattern_data["system"]
        description = next((line.strip() for line in system_prompt.split('\n')[:5] if line.strip() and not line.startswith('#')), "")
        
        pattern_list.append({
            "id": pattern_name,
            "name": pattern_name.replace('_', ' ').title(),
            "description": description
        })
    
    return jsonify({"patterns": pattern_list})

@app.route("/strategies")
def get_strategies():
    """Return a list of all available strategies"""
    strategy_list = []
    
    for strategy_name, strategy_data in STRATEGIES.items():
        strategy_list.append({
            "id": strategy_name,
            "name": strategy_data.get("description", strategy_name.replace('_', ' ').title()),
            "description": strategy_data.get("prompt", "")
        })
    
    return jsonify({"strategies": strategy_list})

if __name__ == "__main__":
    print("Starting Flask application...")
    app.run(host="0.0.0.0", port=5000, debug=True)