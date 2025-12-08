#!/usr/bin/env python3
"""
测试受邀入会后各种功能
包括：加入会议、发送消息、接收消息、获取参与者列表、聊天功能等
"""

import sys
import time
import json
import websocket
import threading
from test_utils import (
    HTTPClient, TestUser, TestMeeting, TestCounter,
    print_test, print_success, print_error, print_info, print_summary,
    Colors
)

# 配置
API_BASE_URL = "http://localhost:8080/api/v1"
WS_BASE_URL = "ws://localhost:8080/signaling/ws"

# 全局变量
counter = TestCounter()
http_client = HTTPClient(API_BASE_URL)
test_data = {}
received_messages = []
message_lock = threading.Lock()


class WebSocketClient:
    """WebSocket 客户端用于测试实时消息"""
    def __init__(self, token: str, meeting_id: str, user_id: str):
        self.token = token
        self.meeting_id = meeting_id
        self.user_id = user_id
        self.ws = None
        self.connected = False
        self.received_messages = []
        
    def connect(self):
        """连接 WebSocket"""
        url = f"{WS_BASE_URL}?token={self.token}&meeting_id={self.meeting_id}"
        try:
            self.ws = websocket.WebSocketApp(
                url,
                on_open=self.on_open,
                on_message=self.on_message,
                on_error=self.on_error,
                on_close=self.on_close
            )
            # 在后台线程运行
            self.ws_thread = threading.Thread(target=self.ws.run_forever, daemon=True)
            self.ws_thread.start()
            # 等待连接建立
            time.sleep(1)
            return self.connected
        except Exception as e:
            print_error(f"WebSocket 连接失败: {e}", counter)
            return False
    
    def on_open(self, ws):
        """连接打开"""
        self.connected = True
        print_info(f"WebSocket 连接已建立 (User: {self.user_id})")
    
    def on_message(self, ws, message):
        """接收消息"""
        try:
            data = json.loads(message)
            with message_lock:
                self.received_messages.append(data)
                received_messages.append(data)
            
            msg_type = data.get('type', '')
            if msg_type == 'chat':
                content = data.get('data', {}).get('content', '')
                from_user = data.get('from', '')
                print_info(f"收到聊天消息 (来自: {from_user}): {content}")
        except Exception as e:
            print_error(f"解析 WebSocket 消息失败: {e}", counter)
    
    def on_error(self, ws, error):
        """错误处理"""
        print_error(f"WebSocket 错误: {error}", counter)
    
    def on_close(self, ws, close_status_code, close_msg):
        """连接关闭"""
        self.connected = False
        print_info(f"WebSocket 连接已关闭")
    
    def send_message(self, content: str):
        """发送聊天消息"""
        if not self.connected or not self.ws:
            return False
        
        message = {
            "type": "chat",
            "from": self.user_id,
            "meeting_id": self.meeting_id,
            "data": {
                "content": content,
                "message_type": "text"
            }
        }
        try:
            self.ws.send(json.dumps(message))
            return True
        except Exception as e:
            print_error(f"发送 WebSocket 消息失败: {e}", counter)
            return False
    
    def close(self):
        """关闭连接"""
        if self.ws:
            self.ws.close()


def test_create_meeting_and_invitation():
    """测试创建会议和邀请码"""
    print_test("创建会议和邀请码")
    
    # 创建主持人用户
    host_user = TestUser(http_client, "host")
    if not host_user.setup():
        print_error("主持人用户设置失败", counter)
        return False
    
    test_data["host_user"] = host_user
    print_success(f"主持人用户创建成功 (User ID: {host_user.user_id})", counter)
    
    # 创建会议
    meeting = TestMeeting(http_client, host_user)
    if not meeting.create():
        print_error("创建会议失败", counter)
        return False
    
    test_data["meeting"] = meeting
    print_success(f"会议创建成功 (Meeting ID: {meeting.meeting_id})", counter)
    
    # 创建邀请码
    status_code, data = http_client.post(
        f"/meetings/{meeting.meeting_id}/invitations",
        headers=host_user.get_auth_header(),
        data={
            "expiration_hours": 24,
            "max_uses": 10
        }
    )
    
    if status_code in [200, 201] and "data" in data and "invite_code" in data["data"]:
        invite_code = data["data"]["invite_code"]
        test_data["invite_code"] = invite_code
        print_success(f"邀请码创建成功 (Code: {invite_code})", counter)
        return True
    else:
        print_error(f"创建邀请码失败 (HTTP {status_code}): {data}", counter)
        return False


def test_join_meeting():
    """测试受邀用户加入会议"""
    print_test("受邀用户加入会议")
    
    if "invite_code" not in test_data:
        print_error("缺少邀请码", counter)
        return False
    
    # 创建受邀用户
    invited_user = TestUser(http_client, "invited")
    if not invited_user.setup():
        print_error("受邀用户设置失败", counter)
        return False
    
    test_data["invited_user"] = invited_user
    print_success(f"受邀用户创建成功 (User ID: {invited_user.user_id})", counter)
    
    # 加入会议
    status_code, data = http_client.post(
        "/meetings/join",
        headers=invited_user.get_auth_header(),
        data={
            "invite_code": test_data["invite_code"]
        }
    )
    
    if status_code == 200 and "data" in data:
        meeting_info = data["data"]
        test_data["joined_meeting_id"] = meeting_info.get("meeting_id")
        test_data["joined_meeting_uuid"] = meeting_info.get("meeting_uuid")
        print_success(f"受邀用户加入会议成功 (Meeting ID: {meeting_info.get('meeting_id')})", counter)
        return True
    else:
        print_error(f"加入会议失败 (HTTP {status_code}): {data}", counter)
        return False


def test_get_participants():
    """测试获取参与者列表"""
    print_test("获取参与者列表")
    
    if "meeting" not in test_data or "invited_user" not in test_data:
        print_error("缺少必要信息", counter)
        return False
    
    meeting = test_data["meeting"]
    invited_user = test_data["invited_user"]
    
    status_code, data = http_client.get(
        f"/meetings/{meeting.meeting_id}/participants",
        headers=invited_user.get_auth_header()
    )
    
    if status_code == 200 and "data" in data and "participants" in data["data"]:
        participants = data["data"]["participants"]
        count = data["data"].get("count", len(participants))
        
        # 检查是否包含两个用户（主持人和受邀用户）
        user_ids = [p.get("user_id") for p in participants]
        host_user_id = test_data["host_user"].user_id
        invited_user_id = invited_user.user_id
        
        if host_user_id in user_ids and invited_user_id in user_ids:
            print_success(f"参与者列表正确 (总数: {count}, 包含主持人和受邀用户)", counter)
            return True
        else:
            print_error(f"参与者列表不完整 (找到: {user_ids}, 期望: [{host_user_id}, {invited_user_id}])", counter)
            return False
    else:
        print_error(f"获取参与者列表失败 (HTTP {status_code}): {data}", counter)
        return False


def test_send_message_via_api():
    """测试通过 API 发送消息"""
    print_test("通过 API 发送消息")
    
    if "meeting" not in test_data or "invited_user" not in test_data:
        print_error("缺少必要信息", counter)
        return False
    
    meeting = test_data["meeting"]
    invited_user = test_data["invited_user"]
    
    message_content = f"测试消息 - {int(time.time())}"
    
    status_code, data = http_client.post(
        f"/meetings/{meeting.meeting_id}/messages",
        headers=invited_user.get_auth_header(),
        data={
            "message_type": "text",
            "content": message_content
        }
    )
    
    if status_code in [200, 201] and "data" in data:
        message_id = data["data"].get("id")
        print_success(f"消息发送成功 (Message ID: {message_id})", counter)
        test_data["sent_message_id"] = message_id
        test_data["sent_message_content"] = message_content
        return True
    else:
        print_error(f"发送消息失败 (HTTP {status_code}): {data}", counter)
        return False


def test_get_messages():
    """测试获取消息列表"""
    print_test("获取消息列表")
    
    if "meeting" not in test_data or "invited_user" not in test_data:
        print_error("缺少必要信息", counter)
        return False
    
    meeting = test_data["meeting"]
    invited_user = test_data["invited_user"]
    
    status_code, data = http_client.get(
        f"/meetings/{meeting.meeting_id}/messages",
        headers=invited_user.get_auth_header()
    )
    
    if status_code == 200 and "data" in data and "messages" in data["data"]:
        messages = data["data"]["messages"]
        count = data["data"].get("count", len(messages))
        
        # 检查是否包含我们发送的消息
        if "sent_message_content" in test_data:
            content_found = any(
                m.get("content") == test_data["sent_message_content"] 
                for m in messages
            )
            if content_found:
                print_success(f"消息列表正确 (总数: {count}, 包含发送的消息)", counter)
                return True
            else:
                print_error("消息列表中未找到发送的消息", counter)
                return False
        else:
            print_success(f"消息列表获取成功 (总数: {count})", counter)
            return True
    else:
        print_error(f"获取消息列表失败 (HTTP {status_code}): {data}", counter)
        return False


def test_websocket_connection():
    """测试 WebSocket 连接"""
    print_test("建立 WebSocket 连接")
    
    if "invited_user" not in test_data or "joined_meeting_uuid" not in test_data:
        print_error("缺少必要信息", counter)
        return False
    
    invited_user = test_data["invited_user"]
    meeting_uuid = test_data["joined_meeting_uuid"]
    
    ws_client = WebSocketClient(
        invited_user.token,
        meeting_uuid,
        str(invited_user.user_id)
    )
    
    if ws_client.connect():
        test_data["invited_ws"] = ws_client
        print_success("WebSocket 连接成功", counter)
        return True
    else:
        print_error("WebSocket 连接失败", counter)
        return False


def test_send_message_via_websocket():
    """测试通过 WebSocket 发送消息"""
    print_test("通过 WebSocket 发送消息")
    
    if "invited_ws" not in test_data:
        print_error("WebSocket 未连接", counter)
        return False
    
    ws_client = test_data["invited_ws"]
    message_content = f"WebSocket 测试消息 - {int(time.time())}"
    
    if ws_client.send_message(message_content):
        test_data["ws_message_content"] = message_content
        # 等待消息发送
        time.sleep(0.5)
        print_success(f"WebSocket 消息发送成功: {message_content}", counter)
        return True
    else:
        print_error("WebSocket 消息发送失败", counter)
        return False


def test_receive_message_via_websocket():
    """测试通过 WebSocket 接收消息"""
    print_test("通过 WebSocket 接收消息")
    
    if "host_user" not in test_data or "joined_meeting_uuid" not in test_data:
        print_error("缺少必要信息", counter)
        return False
    
    # 主持人也连接 WebSocket
    host_user = test_data["host_user"]
    meeting_uuid = test_data["joined_meeting_uuid"]
    
    host_ws = WebSocketClient(
        host_user.token,
        meeting_uuid,
        str(host_user.user_id)
    )
    
    if not host_ws.connect():
        print_error("主持人 WebSocket 连接失败", counter)
        return False
    
    test_data["host_ws"] = host_ws
    time.sleep(1)  # 等待连接稳定
    
    # 主持人发送消息
    test_message = f"主持人消息 - {int(time.time())}"
    if not host_ws.send_message(test_message):
        print_error("主持人发送消息失败", counter)
        return False
    
    # 等待受邀用户接收消息
    time.sleep(2)
    
    # 检查受邀用户是否收到消息
    invited_ws = test_data.get("invited_ws")
    if invited_ws:
        received = invited_ws.received_messages
        message_found = any(
            msg.get("type") == "chat" and 
            msg.get("data", {}).get("content") == test_message
            for msg in received
        )
        
        if message_found:
            print_success(f"受邀用户成功接收消息: {test_message}", counter)
            return True
        else:
            print_error(f"受邀用户未收到消息 (已接收: {len(received)} 条)", counter)
            return False
    else:
        print_error("受邀用户 WebSocket 未连接", counter)
        return False


def cleanup():
    """清理资源"""
    print_info("清理资源...")
    
    if "invited_ws" in test_data:
        test_data["invited_ws"].close()
    
    if "host_ws" in test_data:
        test_data["host_ws"].close()
    
    time.sleep(0.5)


def main():
    """主测试函数"""
    print("=" * 60)
    print("  受邀入会功能测试")
    print("=" * 60)
    print()
    
    try:
        # 1. 创建会议和邀请码
        if not test_create_meeting_and_invitation():
            print_error("测试终止：无法创建会议和邀请码", counter)
            return False
        
        # 2. 受邀用户加入会议
        if not test_join_meeting():
            print_error("测试终止：受邀用户无法加入会议", counter)
            return False
        
        # 3. 获取参与者列表
        if not test_get_participants():
            print_error("测试终止：无法获取参与者列表", counter)
            return False
        
        # 4. 通过 API 发送消息
        if not test_send_message_via_api():
            print_error("测试终止：无法通过 API 发送消息", counter)
            return False
        
        # 5. 获取消息列表
        if not test_get_messages():
            print_error("测试终止：无法获取消息列表", counter)
            return False
        
        # 6. 建立 WebSocket 连接
        if not test_websocket_connection():
            print_error("测试终止：无法建立 WebSocket 连接", counter)
            return False
        
        # 7. 通过 WebSocket 发送消息
        if not test_send_message_via_websocket():
            print_error("测试终止：无法通过 WebSocket 发送消息", counter)
            return False
        
        # 8. 通过 WebSocket 接收消息
        if not test_receive_message_via_websocket():
            print_error("测试终止：无法通过 WebSocket 接收消息", counter)
            return False
        
        return True
        
    except Exception as e:
        print_error(f"测试过程中出现异常: {e}", counter)
        import traceback
        traceback.print_exc()
        return False
    finally:
        cleanup()
        print_summary(counter)


if __name__ == "__main__":
    # 检查是否安装了 websocket-client
    try:
        import websocket
    except ImportError:
        print(f"{Colors.RED}错误: 需要安装 websocket-client 库{Colors.NC}")
        print("请运行: pip install websocket-client")
        sys.exit(1)
    
    success = main()
    sys.exit(0 if success and counter.failed == 0 else 1)










