import os
import shutil
import asyncio
import logging
from typing import Dict, Any

logger = logging.getLogger("Transcoding")

class Transcoder:
    @staticmethod
    async def run_transcoding_pipeline(
        input_path: str,
        output_dir: str,
        watermark_text: str = "ViesMFix",
        enable_watermark: bool = False
    ) -> Dict[str, Any]:
        """Runs FFmpeg process to compile MP4 source to HLS (m3u8) segments"""
        os.makedirs(output_dir, exist_ok=True)
        
        # Verify if ffmpeg executable exists
        ffmpeg_cmd = shutil.which("ffmpeg")
        if not ffmpeg_cmd:
            logger.warning("FFmpeg command not found in system path. Simulating output folder generation...")
            # Simulate transcoding directory creation for testing
            mock_renditions = ["480p", "720p", "1080p"]
            for rend in mock_renditions:
                rend_dir = os.path.join(output_dir, rend)
                os.makedirs(rend_dir, exist_ok=True)
                with open(os.path.join(rend_dir, "index.m3u8"), "w") as f:
                    f.write("#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:10\n#EXTINF:10.0,\nsegment0.ts\n#EXT-X-ENDLIST")
                with open(os.path.join(rend_dir, "segment0.ts"), "w") as f:
                    f.write("MOCK_MEDIA_STREAM_SEGMENT")
                    
            # Root manifest linking all resolutions
            with open(os.path.join(output_dir, "master.m3u8"), "w") as f:
                f.write(
                    "#EXTM3U\n"
                    "#EXT-X-STREAM-INF:BANDWIDTH=800000,RESOLUTION=854x480\n480p/index.m3u8\n"
                    "#EXT-X-STREAM-INF:BANDWIDTH=1400000,RESOLUTION=1280x720\n720p/index.m3u8\n"
                    "#EXT-X-STREAM-INF:BANDWIDTH=2800000,RESOLUTION=1920x1080\n1080p/index.m3u8\n"
                )
                
            return {
                "success": True,
                "master_manifest": os.path.join(output_dir, "master.m3u8"),
                "renditions": mock_renditions,
                "mocked": True
            }

        # Build FFmpeg command with HLS parameters
        # In a real environment, we transcode into multiple bitrates. Let's write the 720p HLS output pipeline
        hls_segment_filename = os.path.join(output_dir, "segment_%03d.ts")
        hls_playlist_filename = os.path.join(output_dir, "master.m3u8")
        
        # Build watermark video filter
        vf_filter = ""
        if enable_watermark:
            # Renders text at top-right corner
            vf_filter = f"-vf \"drawtext=text='{watermark_text}':x=w-tw-10:y=10:fontsize=24:fontcolor=white@0.6\""
            
        cmd = (
            f"ffmpeg -i {input_path} -codec:v libx264 -profile:v main -level 3.1 -preset fast "
            f"{vf_filter} -codec:a aac -b:a 128k "
            f"-f hls -hls_time 6 -hls_list_size 0 "
            f"-hls_segment_filename {hls_segment_filename} {hls_playlist_filename}"
        )
        
        try:
            logger.info(f"Initiating FFmpeg task: {cmd}")
            # Runs process asynchronously to prevent event-loop block
            proc = await asyncio.create_subprocess_shell(
                cmd,
                stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE
            )
            
            stdout, stderr = await proc.communicate()
            if proc.returncode == 0:
                return {
                    "success": True,
                    "master_manifest": hls_playlist_filename,
                    "renditions": ["720p"],
                    "mocked": False
                }
            else:
                logger.error(f"FFmpeg failed with exit code {proc.returncode}. Stderr: {stderr.decode()}")
        except Exception as e:
            logger.error(f"FFmpeg pipeline crashed: {str(e)}")
            
        return {"success": False, "error": "Execution failure"}
