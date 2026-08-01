from flask import Flask, request, jsonify
from flask_cors import CORS
import math

app = Flask(__name__)
CORS(app)

def haversine(lat1, lon1, lat2, lon2):
    """
    Calculate the great circle distance between two points
    on the earth in meters.
    """
    R = 6371000  # meters
    phi1, phi2 = math.radians(lat1), math.radians(lat2)
    dphi = math.radians(lat2 - lat1)
    dlambda = math.radians(lon2 - lon1)
    a = math.sin(dphi / 2)**2 + math.cos(phi1) * math.cos(phi2) * math.sin(dlambda / 2)**2
    return 2 * R * math.atan2(math.sqrt(a), math.sqrt(1 - a))

@app.route('/analyze_routes', methods=['POST'])
def analyze_routes():
    try:
        data = request.json
        routes = data.get('routes', [])
        tomtom_incidents = data.get('tomtom_incidents', [])
        firebase_reports = data.get('firebase_reports', [])

        results = []

        for route in routes:
            points = route.get('points', [])
            traffic_delay = route.get('traffic_delay', 0)

            # Base safety score starts at 100
            safety_score = 100.0

            # 1. Traffic Delay Impact
            # Excessive delay often indicates chaos, accidents, or construction.
            # -1 point for every 60 seconds of delay, max -10
            delay_penalty = min(10.0, traffic_delay / 60.0)
            safety_score -= delay_penalty

            incident_impact_count = 0
            verified_impact_count = 0

            # Sampling to optimize performance (check points along the route)
            # Use a step to check about 20 points along the path
            sample_rate = max(1, len(points) // 20)
            sampled_points = points[::sample_rate]

            for pt in sampled_points:
                lat_p, lon_p = pt[0], pt[1]

                # 2. Analyze TomTom Incidents (Road Hazards)
                for inc in tomtom_incidents:
                    lat_i, lon_i = inc.get('lat'), inc.get('lng')
                    severity = inc.get('severity', 1)
                    if lat_i and lon_i:
                        dist = haversine(lat_p, lon_p, lat_i, lon_i)
                        if dist < 400:  # 400 meters proximity
                            # Penalty based on severity (1-4)
                            penalty = 1.0 + (severity * 1.0)
                            safety_score -= penalty
                            incident_impact_count += 1

                # 3. Analyze Firebase Reports (Verified Crime/Safety Incidents)
                for rep in firebase_reports:
                    lat_r, lon_r = rep.get('lat'), rep.get('lng')
                    if lat_r and lon_r:
                        dist = haversine(lat_p, lon_p, lat_r, lon_r)
                        if dist < 500:  # 500 meters proximity
                            # Verified user reports have high impact
                            safety_score -= 5.0
                            verified_impact_count += 1

            # Normalize safety score
            final_score = max(5, min(100, int(safety_score)))

            # Classification
            classification = "Safe" if final_score >= 75 else "Unsafe"

            results.append({
                "safety_score": final_score,
                "classification": classification,
                "incident_impact": incident_impact_count,
                "verified_impact": verified_impact_count,
                "delay_penalty": round(delay_penalty, 1)
            })

        return jsonify({
            "status": "success",
            "results": results
        })

    except Exception as e:
        return jsonify({"status": "error", "message": str(e)}), 500

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=5000, debug=True)
