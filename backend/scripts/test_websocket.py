#!/usr/bin/env python3
"""
WebSocket 信令服务测试脚本
用于测试 WebSocket 信令服务，支持重复运行
使用标准库，无需额外依赖
"""

import json
import sys
import time
import urllib.request
import urllib.parse
import urllib.error
import threading
import socket
import base64
import hashlib
import struct
from typing import Optional, Dict, Any, List

# 配置
API_BASE_URL = "http://localhost:8080/api/v1"
WS_BASE_URL = "ws://localhost:8080/signaling/ws"
TEST_USERNAME = f"wstest_{int(time.time())}"
TEST_EMAIL = f"wstest_{int(time.time())}@example.com"
TEST_PASSWORD = "testpass123"
TEST_NICKNAME = "WebSocket Test User"

# 计数器
passed = 0
failed = 0
test_data = {}


class Colors:
    RED = '\033[0;31m'
    GREEN = '\033[0;32m'
    YELLOW = '\033[1;33m'
    BLUE = '\033[0;34m'
    NC = '\033[0m'  # No Color


def print_test(msg: str):
    print(f"{Colors.YELLOW}Testing: {msg}{Colors.NC}")


def print_success(msg: str):
    global passed
    print(f"{Colors.GREEN}✓ {msg}{Colors.NC}")
    passed += 1


def print_error(msg: str):
    global failed
    print(f"{Colors.RED}✗ {msg}{Colors.NC}")
    failed += 1


def print_info(msg: str):
    print(f"{Colors.BLUE}ℹ {msg}{Colors.NC}")


def make_request(method: str, url: str, headers: Optional[Dict[str, str]] = None,
                 data: Optional[Dict[str, Any]] = None) -> tuple[int, Dict[str, Any]]:
    """发送HTTP请求"""
    try:
        req_data = None
        if data:
            req_data = json.dumps(data).encode('utf-8')

        req = urllib.request.Request(url, data=req_data, method=method)

        if headers:
            for key, value in headers.items():
                req.add_header(key, value)

        if data:
            req.add_header('Content-Type', 'application/json')

        with urllib.request.urlopen(req, timeout=10) as response:
            status_code = response.getcode()
            body = response.read().decode('utf-8')
            try:
                body_json = json.loads(body)
            except json.JSONDecodeError:
                body_json = {"raw": body}
            return status_code, body_json
    except urllib.error.HTTPError as e:
        body = e.read().decode('utf-8') if e.fp else ""
        try:
            body_json = json.loads(body)
        except json.JSONDecodeError:
            body_json = {"error": body, "raw": body}
        return e.code, body_json
    except Exception as e:
        return 0, {"error": str(e)}


class WebSocketClient:
    """简单的 WebSocket 客户端实现（使用标准库）"""
    
    def __init__(self, url: str):
        self.url = url
        self.sock = None
        self.connected = False
        self.messages = []
        self.messages_lock = threading.Lock()
        
    def connect(self) -> bool:
        """建立 WebSocket 连接"""
        try:
            # Parse URL
            from urllib.parse import urlparse
            parsed = urlparse(self.url)
            host = parsed.hostname
            port = parsed.port or (443 if parsed.scheme == 'wss' else 80)
            path = parsed.path
            if parsed.query:
                path += '?' + parsed.query
            
            # Create socket
            self.sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
            self.sock.settimeout(10)
            self.sock.connect((host, port))
            
            # Send WebSocket handshake
            key = base64.b64encode(hashlib.sha1(f"{int(time.time())}".encode()).digest()).decode()
            handshake = (
                f"GET {path} HTTP/1.1\r\n"
                f"Host: {host}:{port}\r\n"
                f"Upgrade: websocket\r\n"
                f"Connection: Upgrade\r\n"
                f"Sec-WebSocket-Key: {key}\r\n"
                f"Sec-WebSocket-Version: 13\r\n"
                f"\r\n"
            )
            self.sock.send(handshake.encode())
            
            # Read response
            response = self.sock.recv(4096).decode()
            if "101 Switching Protocols" in response:
                self.connected = True
                return True
            else:
                print_error(f"WebSocket handshake failed: {response[:200]}")
                return False
        except Exception as e:
            print_error(f"WebSocket connection error: {str(e)}")
            return False
    
    def send(self, message: Dict[str, Any]):
        """发送消息"""
        if not self.connected:
            return False
        
        try:
            data = json.dumps(message).encode('utf-8')
            # Simple WebSocket frame (masked)
            frame = self._create_frame(data, masked=True)
            self.sock.send(frame)
            return True
        except Exception as e:
            print_error(f"Send error: {str(e)}")
            return False
    
    def receive(self, timeout: float = 5.0) -> Optional[Dict[str, Any]]:
        """接收消息（带超时）"""
        if not self.connected:
            return None
        
        start_time = time.time()
        while time.time() - start_time < timeout:
            try:
                self.sock.settimeout(1.0)
                data = self.sock.recv(4096)
                if data:
                    message = self._parse_frame(data)
                    if message:
                        with self.messages_lock:
                            self.messages.append(message)
                        return message
            except socket.timeout:
                continue
            except Exception as e:
                print_error(f"Receive error: {str(e)}")
                break
        
        return None
    
    def _create_frame(self, data: bytes, masked: bool = True) -> bytes:
        """创建 WebSocket 帧"""
        length = len(data)
        if length < 126:
            header = struct.pack('!BB', 0x81, 0x80 | length)
        elif length < 65536:
            header = struct.pack('!BBH', 0x81, 0x80 | 126, length)
        else:
            header = struct.pack('!BBQ', 0x81, 0x80 | 127, length)
        
        if masked:
            mask = struct.pack('!I', int(time.time() * 1000) & 0xFFFFFFFF)
            masked_data = bytes(data[i] ^ mask[i % 4] for i in range(length))
            return header + mask + masked_data
        else:
            return header + data
    
    def _parse_frame(self, data: bytes) -> Optional[Dict[str, Any]]:
        """解析 WebSocket 帧"""
        if len(data) < 2:
            return None
        
        # Simple frame parsing (assumes text frame, masked)
        # This is a simplified version - production should handle all frame types
        try:
            # Skip frame header and mask
            payload_start = 6 if len(data) > 6 else 2
            payload = data[payload_start:]
            
            # Try to parse as JSON
            text = payload.decode('utf-8')
            return json.loads(text)
        except:
            return None
    
    def close(self):
        """关闭连接"""
        if self.sock:
            try:
                self.sock.close()
            except:
                pass
        self.connected = False


def setup_test_user() -> bool:
    """设置测试用户并获取 token"""
    print_test("设置测试用户")
    
    # 注册用户
    status_code, data = make_request(
        "POST",
        f"{API_BASE_URL}/users/register",
        data={
            "username": TEST_USERNAME,
            "email": TEST_EMAIL,
            "password": TEST_PASSWORD,
            "nickname": TEST_NICKNAME
        }
    )
    
    if status_code not in [200, 201]:
        print_error(f"用户注册失败: {data}")
        return False
    
    # 登录获取 token
    status_code, data = make_request(
        "POST",
        f"{API_BASE_URL}/users/login",
        data={
            "username": TEST_USERNAME,
            "password": TEST_PASSWORD
        }
    )
    
    if status_code == 200 and "data" in data and "token" in data["data"]:
        test_data["token"] = data["data"]["token"]
        test_data["user_id"] = data["data"]["user_id"]
        print_success("测试用户设置成功")
        return True
    else:
        print_error(f"登录失败: {data}")
        return False


def setup_test_meeting() -> bool:
    """设置测试会议"""
    print_test("设置测试会议")
    
    if "token" not in test_data:
        print_error("缺少 token")
        return False
    
    status_code, data = make_request(
        "POST",
        f"{API_BASE_URL}/meetings",
        headers={"Authorization": f"Bearer {test_data['token']}"},
        data={
            "title": f"WebSocket Test Meeting {int(time.time())}",
            "description": "Test meeting for WebSocket signaling",
            "max_participants": 10
        }
    )
    
    if status_code in [200, 201] and "data" in data and "id" in data["data"]:
        test_data["meeting_id"] = str(data["data"]["id"])
        print_success(f"测试会议创建成功 (Meeting ID: {test_data['meeting_id']})")
        return True
    else:
        print_error(f"创建会议失败: {data}")
        return False


def test_websocket_connection() -> bool:
    """测试 WebSocket 连接"""
    print_test("WebSocket 连接测试")
    
    if "token" not in test_data or "meeting_id" not in test_data:
        print_error("缺少必要信息")
        return False
    
    url = f"{WS_BASE_URL}?token={test_data['token']}&meeting_id={test_data['meeting_id']}"
    
    try:
        client = WebSocketClient(url)
        if client.connect():
            test_data["ws_client"] = client
            print_success("WebSocket 连接成功")
            return True
        else:
            print_error("WebSocket 连接失败")
            return False
    except Exception as e:
        print_error(f"WebSocket 连接异常: {str(e)}")
        return False


def test_receive_join_message() -> bool:
    """测试接收 join 消息"""
    print_test("接收 join 消息")
    
    if "ws_client" not in test_data:
        print_error("WebSocket 客户端不存在")
        return False
    
    client = test_data["ws_client"]
    
    # 等待 join 消息（服务器会在连接时发送）
    message = client.receive(timeout=3.0)
    
    if message and message.get("type") == "join":
        print_success("成功接收 join 消息")
        print_info(f"Join message: {json.dumps(message, indent=2)}")
        return True
    else:
        print_error(f"未收到 join 消息，收到: {message}")
        return False


def test_send_offer() -> bool:
    """测试发送 offer 消息"""
    print_test("发送 offer 消息")
    
    if "ws_client" not in test_data:
        print_error("WebSocket 客户端不存在")
        return False
    
    client = test_data["ws_client"]
    
    offer_message = {
        "type": "offer",
        "data": {
            "sdp": "v=0\r\no=- 123456789 2 IN IP4 127.0.0.1\r\ns=-\r\nt=0 0\r\n"
        }
    }
    
    if client.send(offer_message):
        print_success("成功发送 offer 消息")
        return True
    else:
        print_error("发送 offer 消息失败")
        return False


def test_send_answer() -> bool:
    """测试发送 answer 消息"""
    print_test("发送 answer 消息")
    
    if "ws_client" not in test_data:
        print_error("WebSocket 客户端不存在")
        return False
    
    client = test_data["ws_client"]
    
    answer_message = {
        "type": "answer",
        "to": "other_user_id",  # 示例目标用户
        "data": {
            "sdp": "v=0\r\no=- 987654321 2 IN IP4 127.0.0.1\r\ns=-\r\nt=0 0\r\n"
        }
    }
    
    if client.send(answer_message):
        print_success("成功发送 answer 消息")
        return True
    else:
        print_error("发送 answer 消息失败")
        return False


def test_send_candidate() -> bool:
    """测试发送 candidate 消息"""
    print_test("发送 candidate 消息")
    
    if "ws_client" not in test_data:
        print_error("WebSocket 客户端不存在")
        return False
    
    client = test_data["ws_client"]
    
    candidate_message = {
        "type": "candidate",
        "to": "other_user_id",
        "data": {
            "candidate": "candidate:1 1 UDP 2130706431 192.168.1.100 8998 typ host"
        }
    }
    
    if client.send(candidate_message):
        print_success("成功发送 candidate 消息")
        return True
    else:
        print_error("发送 candidate 消息失败")
        return False


def test_send_status_messages() -> bool:
    """测试发送状态消息（mute/video/screen_share）"""
    print_test("发送状态消息")
    
    if "ws_client" not in test_data:
        print_error("WebSocket 客户端不存在")
        return False
    
    client = test_data["ws_client"]
    
    messages = [
        {"type": "mute", "data": {"is_muted": True}},
        {"type": "video", "data": {"is_video_on": False}},
        {"type": "screen_share", "data": {"is_sharing": True}},
    ]
    
    success_count = 0
    for msg in messages:
        if client.send(msg):
            success_count += 1
    
    if success_count == len(messages):
        print_success(f"成功发送所有状态消息 ({success_count}/{len(messages)})")
        return True
    else:
        print_error(f"部分状态消息发送失败 ({success_count}/{len(messages)})")
        return False


def test_send_chat() -> bool:
    """测试发送聊天消息"""
    print_test("发送聊天消息")
    
    if "ws_client" not in test_data:
        print_error("WebSocket 客户端不存在")
        return False
    
    client = test_data["ws_client"]
    
    chat_message = {
        "type": "chat",
        "data": {
            "message": "Hello from WebSocket test!"
        }
    }
    
    if client.send(chat_message):
        print_success("成功发送聊天消息")
        return True
    else:
        print_error("发送聊天消息失败")
        return False


def test_websocket_close() -> bool:
    """测试关闭 WebSocket 连接"""
    print_test("关闭 WebSocket 连接")
    
    if "ws_client" not in test_data:
        print_error("WebSocket 客户端不存在")
        return False
    
    client = test_data["ws_client"]
    client.close()
    
    if not client.connected:
        print_success("WebSocket 连接已关闭")
        return True
    else:
        print_error("WebSocket 连接关闭失败")
        return False


def main():
    """主测试流程"""
    print("=" * 60)
    print("  WebSocket 信令服务测试脚本")
    print("=" * 60)
    print()
    
    # 设置测试环境
    if not setup_test_user():
        print_error("测试环境设置失败，退出")
        sys.exit(1)
    
    if not setup_test_meeting():
        print_error("测试会议设置失败，退出")
        sys.exit(1)
    
    print()
    
    # WebSocket 测试
    test_websocket_connection()
    time.sleep(1)  # 等待连接稳定
    
    test_receive_join_message()
    test_send_offer()
    test_send_answer()
    test_send_candidate()
    test_send_status_messages()
    test_send_chat()
    test_websocket_close()
    
    # 输出结果
    print()
    print("=" * 60)
    print("  测试结果汇总")
    print("=" * 60)
    print(f"{Colors.GREEN}通过: {passed}{Colors.NC}")
    print(f"{Colors.RED}失败: {failed}{Colors.NC}")
    print(f"总计: {passed + failed}")
    print()
    
    if failed == 0:
        print(f"{Colors.GREEN}所有测试通过！{Colors.NC}")
        sys.exit(0)
    else:
        print(f"{Colors.RED}部分测试失败！{Colors.NC}")
        sys.exit(1)


if __name__ == "__main__":
    main()
