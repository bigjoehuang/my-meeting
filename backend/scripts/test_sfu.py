#!/usr/bin/env python3
"""
WebRTC SFU 服务器测试脚本
测试 SFU 服务器的基本功能，包括：
1. WebSocket 连接
2. WebRTC offer/answer 交换
3. ICE candidate 交换
"""

import json
import time
import websocket
import threading
from typing import Optional, Dict, Any
import sys
import os
from datetime import datetime

# 添加 test_utils 路径
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_utils import (
    HTTPClient, TestUser, TestCounter,
    print_test, print_success, print_error, print_info, print_summary
)

# 配置
API_BASE_URL = "http://localhost:8080/api/v1"
WS_BASE_URL = "ws://localhost:8080/signaling/ws"

class WebRTCClient:
    """WebRTC 客户端模拟器"""
    def __init__(self, ws_url: str, token: str, meeting_id: str, user_id: int, username: str):
        self.ws_url = ws_url
        self.token = token
        self.meeting_id = meeting_id
        self.user_id = user_id
        self.username = username
        self.ws: Optional[websocket.WebSocketApp] = None
        self.connected = False
        self.messages_received = []
        self.offer_received = False
        self.answer_received = False
        self.candidate_received = False
        
    def connect(self) -> bool:
        """连接到 WebSocket"""
        try:
            url = f"{self.ws_url}?token={self.token}&meeting_id={self.meeting_id}"
            self.ws = websocket.WebSocketApp(
                url,
                on_open=self.on_open,
                on_message=self.on_message,
                on_error=self.on_error,
                on_close=self.on_close
            )
            
            # 在单独的线程中运行
            wst = threading.Thread(target=self.ws.run_forever)
            wst.daemon = True
            wst.start()
            
            # 等待连接
            timeout = 5
            elapsed = 0
            while not self.connected and elapsed < timeout:
                time.sleep(0.1)
                elapsed += 0.1
            
            return self.connected
        except Exception as e:
            print_error(f"连接错误: {e}")
            return False
    
    def on_open(self, ws):
        """WebSocket 连接打开"""
        self.connected = True
        print_info(f"客户端 {self.username} WebSocket 连接成功")
    
    def on_message(self, ws, message):
        """接收消息"""
        try:
            data = json.loads(message)
            self.messages_received.append(data)
            
            msg_type = data.get("type")
            print_info(f"客户端 {self.username} 收到消息: {msg_type}")
            
            if msg_type == "connected":
                print_success(f"客户端 {self.username} 收到连接确认")
            elif msg_type == "answer":
                self.answer_received = True
                print_success(f"客户端 {self.username} 收到 answer")
            elif msg_type == "candidate":
                self.candidate_received = True
                print_info(f"客户端 {self.username} 收到 candidate")
            elif msg_type == "join":
                print_info(f"客户端 {self.username} 收到 join 通知")
        except Exception as e:
            print_error(f"解析消息错误: {e}")
    
    def on_error(self, ws, error):
        """WebSocket 错误"""
        print_error(f"客户端 {self.username} WebSocket 错误: {error}")
    
    def on_close(self, ws, close_status_code, close_msg):
        """WebSocket 关闭"""
        self.connected = False
        print_info(f"客户端 {self.username} WebSocket 连接关闭")
    
    def send_offer(self) -> bool:
        """发送 WebRTC offer"""
        if not self.connected or not self.ws:
            return False
        
        # 模拟一个简单的 offer SDP
        offer_sdp = """v=0
o=- 1234567890 2 IN IP4 127.0.0.1
s=-
t=0 0
a=group:BUNDLE 0 1
a=msid-semantic: WMS
m=audio 9 UDP/TLS/RTP/SAVPF 111
c=IN IP4 0.0.0.0
a=rtcp:9 IN IP4 0.0.0.0
a=ice-ufrag:test
a=ice-pwd:test
a=fingerprint:sha-256 test
a=setup:actpass
a=mid:0
a=sendrecv
a=rtpmap:111 opus/48000/2
m=video 9 UDP/TLS/RTP/SAVPF 96
c=IN IP4 0.0.0.0
a=rtcp:9 IN IP4 0.0.0.0
a=ice-ufrag:test
a=ice-pwd:test
a=fingerprint:sha-256 test
a=setup:actpass
a=mid:1
a=sendrecv
a=rtpmap:96 VP8/90000
"""
        
        message = {
            "type": "offer",
            "data": {
                "sdp": offer_sdp,
                "type": "offer"
            }
        }
        
        try:
            self.ws.send(json.dumps(message))
            print_info(f"客户端 {self.username} 发送 offer")
            return True
        except Exception as e:
            print_error(f"发送 offer 错误: {e}")
            return False
    
    def send_candidate(self) -> bool:
        """发送 ICE candidate"""
        if not self.connected or not self.ws:
            return False
        
        message = {
            "type": "candidate",
            "data": {
                "candidate": "candidate:1 1 UDP 2130706431 192.168.1.1 54321 typ host",
                "sdpMLineIndex": 0,
                "sdpMid": "0"
            }
        }
        
        try:
            self.ws.send(json.dumps(message))
            print_info(f"客户端 {self.username} 发送 candidate")
            return True
        except Exception as e:
            print_error(f"发送 candidate 错误: {e}")
            return False
    
    def close(self):
        """关闭连接"""
        if self.ws:
            self.ws.close()
        self.connected = False

def test_sfu_basic(counter: TestCounter):
    """测试 SFU 基本功能"""
    print_test("测试 SFU 基本功能")
    
    # 创建测试用户和会议
    client = HTTPClient(API_BASE_URL)
    user = TestUser(client, "sfu_test")
    
    if not user.setup():
        print_error("用户设置失败", counter)
        return
    
    # 创建会议
    from datetime import datetime
    status_code, data = client.post(
        "/meetings",
        headers=user.get_auth_header(),
        data={
            "title": "SFU Test Meeting",
            "description": "Test meeting for SFU",
            "max_participants": 10,
            "start_time": datetime.now().isoformat() + "Z"
        }
    )
    
    if status_code not in [200, 201] or "data" not in data:
        print_error("会议创建失败", counter)
        return
    
    meeting_id = data["data"].get("meeting_id") or str(data["data"].get("id"))
    if not meeting_id:
        print_error("无法获取会议ID", counter)
        return
    
    # 创建 WebRTC 客户端
    client1 = WebRTCClient(
        WS_BASE_URL,
        user.token,
        meeting_id,
        user.user_id,
        "Client1"
    )
    
    # 连接第一个客户端
    if not client1.connect():
        print_error("客户端1连接失败", counter)
        return
    
    time.sleep(1)  # 等待连接稳定
    
    # 发送 offer
    if not client1.send_offer():
        print_error("发送 offer 失败", counter)
        client1.close()
        return
    
    time.sleep(2)  # 等待服务器响应
    
    # 检查是否收到 answer
    if client1.answer_received:
        print_success("收到 answer，SFU 响应正常", counter)
    else:
        print_error("未收到 answer", counter)
    
    # 发送 candidate
    client1.send_candidate()
    time.sleep(1)
    
    client1.close()
    time.sleep(0.5)

def test_sfu_multiple_clients(counter: TestCounter):
    """测试多个客户端连接"""
    print_test("测试多个客户端连接")
    
    # 创建测试用户和会议
    client = HTTPClient(API_BASE_URL)
    user1 = TestUser(client, "sfu_multi1")
    user2 = TestUser(client, "sfu_multi2")
    
    if not user1.setup() or not user2.setup():
        print_error("用户设置失败", counter)
        return
    
    # 创建会议
    status_code, data = client.post(
        "/meetings",
        headers=user1.get_auth_header(),
        data={
            "title": "SFU Multi Test Meeting",
            "description": "Test meeting for multiple clients",
            "max_participants": 10,
            "start_time": datetime.now().isoformat() + "Z"
        }
    )
    
    if status_code not in [200, 201] or "data" not in data:
        print_error("会议创建失败", counter)
        return
    
    meeting_id = data["data"].get("meeting_id") or str(data["data"].get("id"))
    if not meeting_id:
        print_error("无法获取会议ID", counter)
        return
    
    # 创建两个客户端
    client1 = WebRTCClient(
        WS_BASE_URL,
        user1.token,
        meeting_id,
        user1.user_id,
        "Client1"
    )
    
    client2 = WebRTCClient(
        WS_BASE_URL,
        user2.token,
        meeting_id,
        user2.user_id,
        "Client2"
    )
    
    # 连接两个客户端
    if not client1.connect() or not client2.connect():
        print_error("客户端连接失败", counter)
        client1.close()
        client2.close()
        return
    
    time.sleep(1)  # 等待连接稳定
    
    # 两个客户端都发送 offer
    client1.send_offer()
    time.sleep(0.5)
    client2.send_offer()
    
    time.sleep(2)  # 等待服务器响应
    
    # 检查两个客户端是否都收到 answer
    if client1.answer_received and client2.answer_received:
        print_success("多个客户端连接和信令交换正常", counter)
    else:
        print_error(f"客户端1收到answer: {client1.answer_received}, 客户端2收到answer: {client2.answer_received}", counter)
    
    client1.close()
    client2.close()
    time.sleep(0.5)

def main():
    """主测试函数"""
    print("=" * 60)
    print("WebRTC SFU 服务器测试")
    print("=" * 60)
    
    counter = TestCounter()
    
    # 运行测试
    test_sfu_basic(counter)
    time.sleep(1)
    
    test_sfu_multiple_clients(counter)
    
    # 打印结果
    print_summary(counter)

if __name__ == "__main__":
    main()

