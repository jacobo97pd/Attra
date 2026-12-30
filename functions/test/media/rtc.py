"""Transporte WebRTC real entre dos participantes sintéticos de prueba."""
import asyncio
import json
import sys
import array
import math
from livekit import rtc

async def run():
    config = json.loads(sys.stdin.readline())
    rooms = [rtc.Room(), rtc.Room()]
    streams = []
    subscribed = [asyncio.Event(), asyncio.Event()]
    received = [set(), set()]
    video = config["video"]
    expected = {"audio","video"} if video else {"audio"}
    reports = [dict(), dict()]

    async def consume(i, track):
        kind = "audio" if track.kind == rtc.TrackKind.KIND_AUDIO else "video"
        stream = rtc.AudioStream(track) if kind == "audio" else rtc.VideoStream(track)
        try:
            async for event in stream:
                if kind == "audio" and max(map(abs, event.frame.data)) < 100:
                    continue
                if kind == "video" and (event.frame.width, event.frame.height) != (160,120):
                    continue
                reports[i][kind] = reports[i].get(kind, 0) + 1
                if reports[i][kind] >= 3:
                    received[i].add(kind)
                    if received[i] == expected:
                        subscribed[i].set()
                    break
        finally:
            await stream.aclose()

    def attach(i, room):
        @room.on("track_subscribed")
        def track_subscribed(track, publication, participant):
            streams.append(asyncio.create_task(consume(i, track)))

    async def publisher(i, room):
        audio = rtc.AudioSource(48000, 1, queue_size_ms=120)
        at = rtc.LocalAudioTrack.create_audio_track("test-audio", audio)
        await room.local_participant.publish_track(at,
            rtc.TrackPublishOptions(source=rtc.TrackSource.SOURCE_MICROPHONE))
        if video:
            source = rtc.VideoSource(160,120)
            vt = rtc.LocalVideoTrack.create_video_track("test-video", source)
            await room.local_participant.publish_track(vt,
                rtc.TrackPublishOptions(source=rtc.TrackSource.SOURCE_CAMERA))
        samples = array.array('h', (int(7200*math.sin(2*math.pi*(500+200*i)*j/48000)) for j in range(480)))
        frame = rtc.AudioFrame(samples.tobytes(),48000,1,480)
        try:
            for n in range(1200):
                if all(e.is_set() for e in subscribed):
                    break
                await audio.capture_frame(frame)
                if video and n % 5 == 0:
                    rgba = bytes([255*i,n%250,255-255*i,255])*(160*120)
                    source.capture_frame(rtc.VideoFrame(160,120,rtc.VideoBufferType.RGBA,rgba))
                await asyncio.sleep(.01)
        finally:
            await audio.aclose()
            if video:
                await source.aclose()

    try:
        for i,room in enumerate(rooms):
            attach(i,room)
        await asyncio.gather(*(r.connect("ws://127.0.0.1:17880", t) for r,t in zip(rooms,config["tokens"])))
        assert all(not r.is_recording for r in rooms)
        await asyncio.wait_for(asyncio.gather(*(publisher(i,r) for i,r in enumerate(rooms))),22)
        assert all(e.is_set() for e in subscribed), reports
        assert all(len(r.remote_participants) == 1 for r in rooms)
        print(json.dumps({"tracks": reports, "recording": False}), flush=True)
        for _ in range(80):
            if all(not r.isconnected() for r in rooms):
                print("CLOSED",flush=True)
                return
            await asyncio.sleep(.1)
        raise AssertionError("El servidor no ha cerrado ambos transportes")
    finally:
        await asyncio.gather(*(r.disconnect() for r in rooms),return_exceptions=True)
        for task in streams:
            task.cancel()
        await asyncio.gather(*streams,return_exceptions=True)

if __name__ == "__main__":
    asyncio.run(asyncio.wait_for(run(),48))

