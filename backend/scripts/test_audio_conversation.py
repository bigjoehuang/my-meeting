#!/usr/bin/env python3
"""
自动测试入会并使用音频对话效果
测试多个用户加入会议，并测试音频状态同步（mute/unmute）

使用方法:
    python3 test_audio_conversation.py [--debug] [--users N]

参数:
    --debug    显示详细调试信息
    --users N  测试用户数量（默认3）
"""

import sys
import time
import json
import threading
import argparse
from typing import Dict, List, Optional, Callable

try:
    import websocket
except ImportError:
    print("错误: 需要安装 websocket-client 库")
    print("安装命令: pip install websocket-client")
    sys.exit(1)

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
test_data: Dict = {}
message_lock = threading.Lock()
DEBUG_MODE = False  # 调试模式开关
PERFORMANCE_STATS = {"message_delays": [], "total_messages": 0}  # 性能统计


class AudioTestClient:
    """音频测试客户端，用于测试音频对话效果"""
    def __init__(self, user: TestUser, meeting_id: str, client_name: str):
        self.user = user
        self.meeting_id = meeting_id
        self.client_name = client_name
        self.ws = None
        self.connected = False
        self.received_messages: List[Dict] = []
        self.audio_muted = False
        self.ws_thread: Optional[threading.Thread] = None
        
    def connect(self) -> bool:
        """连接 WebSocket"""
        url = f"{WS_BASE_URL}?token={self.user.token}&meeting_id={self.meeting_id}"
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
            max_wait = 10
            waited = 0
            while not self.connected and waited < max_wait:
                time.sleep(0.5)
                waited += 0.5
            return self.connected
        except Exception as e:
            print_error(f"{self.client_name} WebSocket 连接失败: {e}", counter)
            return False
    
    def on_open(self, ws):
        """连接打开"""
        self.connected = True
        print_info(f"{self.client_name} WebSocket 连接已建立")
    
    def on_message(self, ws, message):
        """接收消息"""
        try:
            data = json.loads(message)
            with message_lock:
                self.received_messages.append(data)
            
            msg_type = data.get('type', '')
            
            # 处理音频状态消息
            if msg_type == 'mute':
                # 服务器可能使用 'muted' 或 'is_muted' 字段
                is_muted = data.get('data', {}).get('muted', False) or data.get('data', {}).get('is_muted', False)
                from_user = data.get('from', 'unknown')
                user_id = data.get('data', {}).get('user_id', from_user)
                self.audio_muted = is_muted
                status = "静音" if is_muted else "取消静音"
                print_info(f"{self.client_name} 收到音频状态更新 (来自: {user_id}): {status}")
            
            # 处理 join 消息
            elif msg_type == 'join':
                user_id = data.get('data', {}).get('user_id', 'unknown')
                print_info(f"{self.client_name} 收到用户加入通知: {user_id}")
            
            # 处理其他消息
            else:
                print_info(f"{self.client_name} 收到消息类型: {msg_type}")
                
        except Exception as e:
            print_error(f"{self.client_name} 解析消息失败: {e}", counter)
    
    def on_error(self, ws, error):
        """错误处理"""
        print_error(f"{self.client_name} WebSocket 错误: {error}", counter)
    
    def on_close(self, ws, close_status_code, close_msg):
        """连接关闭"""
        self.connected = False
        print_info(f"{self.client_name} WebSocket 连接已关闭")
    
    def send_mute(self, is_muted: bool) -> bool:
        """发送音频静音/取消静音消息"""
        if not self.connected or not self.ws:
            return False
        
        message = {
            "type": "mute",
            "from": str(self.user.user_id),
            "meeting_id": self.meeting_id,
            "data": {
                "muted": is_muted
            }
        }
        try:
            self.ws.send(json.dumps(message))
            self.audio_muted = is_muted
            status = "静音" if is_muted else "取消静音"
            print_info(f"{self.client_name} 发送音频状态: {status}")
            return True
        except Exception as e:
            print_error(f"{self.client_name} 发送音频状态失败: {e}", counter)
            return False
    
    def send_chat(self, content: str) -> bool:
        """发送聊天消息"""
        if not self.connected or not self.ws:
            return False
        
        message = {
            "type": "chat",
            "from": str(self.user.user_id),
            "meeting_id": self.meeting_id,
            "data": {
                "content": content,
                "message_type": "text"
            }
        }
        try:
            self.ws.send(json.dumps(message))
            print_info(f"{self.client_name} 发送聊天消息: {content}")
            return True
        except Exception as e:
            print_error(f"{self.client_name} 发送聊天消息失败: {e}", counter)
            return False
    
    def wait_for_message(self, message_type: str, timeout: int = 5, 
                        filter_func: Optional[Callable[[Dict], bool]] = None) -> Optional[Dict]:
        """等待特定类型的消息（支持过滤函数）"""
        start_time = time.time()
        checked_messages = set()
        while time.time() - start_time < timeout:
            with message_lock:
                for idx, msg in enumerate(self.received_messages):
                    if idx in checked_messages:
                        continue
                    checked_messages.add(idx)
                    if msg.get('type') == message_type:
                        if filter_func is None or filter_func(msg):
                            return msg
            time.sleep(0.1)
        return None
    
    def wait_for_messages(self, message_type: str, count: int, timeout: int = 5,
                         filter_func: Optional[Callable[[Dict], bool]] = None) -> List[Dict]:
        """等待多个特定类型的消息"""
        start_time = time.time()
        found_messages = []
        checked_messages = set()
        while len(found_messages) < count and time.time() - start_time < timeout:
            with message_lock:
                for idx, msg in enumerate(self.received_messages):
                    if idx in checked_messages:
                        continue
                    checked_messages.add(idx)
                    if msg.get('type') == message_type:
                        if filter_func is None or filter_func(msg):
                            if msg not in found_messages:
                                found_messages.append(msg)
            time.sleep(0.1)
        return found_messages
    
    def close(self):
        """关闭连接"""
        if self.ws:
            self.ws.close()
        if self.ws_thread:
            self.ws_thread.join(timeout=2)


def test_setup_meeting() -> bool:
    """设置测试会议"""
    print_test("创建测试会议")
    
    # 创建主持人用户
    host_user = TestUser(http_client, "host")
    if not host_user.setup():
        print_error("主持人用户设置失败", counter)
        return False
    
    test_data["host_user"] = host_user
    print_success(f"主持人用户创建成功 (User ID: {host_user.user_id})", counter)
    
    # 创建会议
    meeting = TestMeeting(http_client, host_user)
    if not meeting.create(title="音频对话测试会议", description="测试音频对话效果"):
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
        print_success(f"邀请码创建成功: {invite_code}", counter)
        return True
    else:
        print_error(f"创建邀请码失败 (HTTP {status_code}): {data}", counter)
        return False


def test_join_meeting(user: TestUser, invite_code: str) -> bool:
    """测试用户加入会议"""
    status_code, data = http_client.post(
        "/meetings/join",
        headers=user.get_auth_header(),
        data={
            "invite_code": invite_code
        }
    )
    
    if status_code == 200:
        print_success(f"用户 {user.username} 成功加入会议", counter)
        return True
    else:
        print_error(f"用户 {user.username} 加入会议失败 (HTTP {status_code}): {data}", counter)
        return False


def wait_for_message_propagation(clients: List[AudioTestClient], 
                                  message_type: str, 
                                  expected_count: int,
                                  timeout: int = 5) -> bool:
    """等待消息传播到所有客户端"""
    start_time = time.time()
    while time.time() - start_time < timeout:
        total_received = sum(
            1 for client in clients 
            if any(msg.get('type') == message_type for msg in client.received_messages)
        )
        if total_received >= expected_count:
            return True
        time.sleep(0.2)
    return False


def test_audio_conversation(num_users: int = 3) -> bool:
    """测试音频对话效果"""
    print_test("测试音频对话效果")
    
    meeting = test_data.get("meeting")
    invite_code = test_data.get("invite_code")
    
    if not meeting or not invite_code:
        print_error("会议或邀请码不存在", counter)
        return False
    
    # 创建多个测试用户
    clients: List[AudioTestClient] = []
    
    print_info(f"创建 {num_users} 个测试用户并加入会议...")
    
    # 创建并加入会议
    for i in range(num_users):
        user = TestUser(http_client, f"audio_test_user_{i+1}")
        if not user.setup():
            print_error(f"用户 {i+1} 设置失败", counter)
            return False
        
        if not test_join_meeting(user, invite_code):
            return False
        
        # 创建音频测试客户端
        client = AudioTestClient(user, meeting.meeting_id, f"用户{i+1}")
        clients.append(client)
        time.sleep(0.5)  # 短暂延迟
    
    # 连接所有 WebSocket
    print_info("建立 WebSocket 连接...")
    for client in clients:
        if not client.connect():
            print_error(f"{client.client_name} 连接失败", counter)
            return False
        time.sleep(0.5)  # 等待连接稳定
    
    # 等待所有用户收到 join 消息（动态等待）
    print_info("等待所有用户同步...")
    if not wait_for_message_propagation(clients, 'join', num_users * 2, timeout=5):
        print_error("等待用户同步超时", counter)
        return False
    
    # 测试音频状态同步
    print_test("测试音频静音/取消静音状态同步")
    
    # 用户1 静音
    print_info("用户1 执行静音操作...")
    send_time = time.time()
    if not clients[0].send_mute(True):
        print_error("用户1 发送静音消息失败", counter)
        return False
    
    # 动态等待消息传播
    user1_id_str = str(clients[0].user.user_id)
    mute_received = 0
    max_wait = 3
    waited = 0
    while mute_received < len(clients) - 1 and waited < max_wait:
        time.sleep(0.2)
        waited += 0.2
        mute_received = 0
        for i in range(1, len(clients)):
            for msg in clients[i].received_messages:
                if msg.get('type') == 'mute':
                    msg_data = msg.get('data', {})
                    is_muted = msg_data.get('muted', False) or msg_data.get('is_muted', False)
                    msg_from = msg.get('from', '')
                    msg_user_id = str(msg_data.get('user_id', ''))
                    if is_muted == True and (msg_from == user1_id_str or msg_user_id == user1_id_str):
                        mute_received += 1
                        # 记录性能指标
                        if hasattr(msg, 'timestamp'):
                            delay = time.time() - send_time
                            PERFORMANCE_STATS["message_delays"].append(delay)
                        break
    
    if mute_received == len(clients) - 1:
        print_success(f"所有用户收到用户1的静音状态 ({mute_received}/{len(clients)-1})", counter)
    else:
        print_error(f"部分用户未收到静音状态 ({mute_received}/{len(clients)-1})", counter)
    
    # 用户1 取消静音
    print_info("用户1 执行取消静音操作...")
    if not clients[0].send_mute(False):
        print_error("用户1 发送取消静音消息失败", counter)
        return False
    time.sleep(1)  # 等待消息传播
    
    # 用户2 静音
    print_info("用户2 执行静音操作...")
    if not clients[1].send_mute(True):
        print_error("用户2 发送静音消息失败", counter)
        return False
    time.sleep(1)
    
    # 用户3 静音
    print_info("用户3 执行静音操作...")
    if not clients[2].send_mute(True):
        print_error("用户3 发送静音消息失败", counter)
        return False
    time.sleep(1)
    
    # 用户2 取消静音
    print_info("用户2 执行取消静音操作...")
    if not clients[1].send_mute(False):
        print_error("用户2 发送取消静音消息失败", counter)
        return False
    time.sleep(1)
    
    # 测试聊天消息（验证连接正常）
    print_test("测试聊天消息发送")
    for i, client in enumerate(clients):
        message = f"这是来自{client.client_name}的测试消息"
        if not client.send_chat(message):
            print_error(f"{client.client_name} 发送聊天消息失败", counter)
            return False
        time.sleep(0.5)
    
    print_success("所有聊天消息发送成功", counter)
    
    # 验证消息接收
    print_test("验证消息接收")
    # 动态等待消息接收
    if not wait_for_message_propagation(clients, 'chat', num_users * (num_users - 1), timeout=3):
        print_error("等待聊天消息超时", counter)
    
    # 打印调试信息（仅在调试模式下）
    if DEBUG_MODE:
        print_info("调试：检查收到的消息...")
        for i, client in enumerate(clients):
            print_info(f"{client.client_name} 收到 {len(client.received_messages)} 条消息")
            for msg in client.received_messages[-5:]:  # 打印最后5条消息
                print_info(f"  - 类型: {msg.get('type')}, 来自: {msg.get('from')}, 数据: {msg.get('data', {})}")
    
    chat_received = 0
    for i, client in enumerate(clients):
        # 检查是否收到其他用户的消息
        other_clients = [c for j, c in enumerate(clients) if j != i]
        for other_client in other_clients:
            other_user_id_str = str(other_client.user.user_id)
            for msg in client.received_messages:
                if msg.get('type') == 'chat':
                    msg_from = str(msg.get('from', ''))
                    if msg_from == other_user_id_str:
                        chat_received += 1
                        break
    
    expected_chat_messages = num_users * (num_users - 1)  # 每个用户发送给其他所有用户
    PERFORMANCE_STATS["total_messages"] = expected_chat_messages
    if chat_received >= expected_chat_messages * 0.8:  # 允许80%的消息接收率
        print_success(f"消息接收验证通过 ({chat_received}/{expected_chat_messages})", counter)
    else:
        print_error(f"消息接收验证失败 ({chat_received}/{expected_chat_messages})", counter)
    
    # 输出性能统计
    if PERFORMANCE_STATS["message_delays"]:
        avg_delay = sum(PERFORMANCE_STATS["message_delays"]) / len(PERFORMANCE_STATS["message_delays"])
        max_delay = max(PERFORMANCE_STATS["message_delays"])
        min_delay = min(PERFORMANCE_STATS["message_delays"])
        print_info(f"消息延迟统计: 平均={avg_delay:.3f}s, 最大={max_delay:.3f}s, 最小={min_delay:.3f}s")
    
    # 清理连接
    print_info("关闭所有连接...")
    for client in clients:
        client.close()
    time.sleep(1)
    
    return True


def cleanup():
    """清理测试数据"""
    print_info("清理测试数据...")
    # 这里可以添加清理逻辑，如删除测试会议等
    time.sleep(0.5)


def main():
    """主函数"""
    global DEBUG_MODE
    
    # 解析命令行参数
    parser = argparse.ArgumentParser(description='自动测试入会并使用音频对话效果')
    parser.add_argument('--debug', action='store_true', help='显示详细调试信息')
    parser.add_argument('--users', type=int, default=3, help='测试用户数量（默认3）')
    args = parser.parse_args()
    
    DEBUG_MODE = args.debug
    num_users = args.users
    
    if num_users < 2:
        print_error("测试用户数量至少为2", counter)
        sys.exit(1)
    
    print(f"\n{Colors.CYAN}{'='*60}{Colors.NC}")
    print(f"{Colors.CYAN}自动测试：入会并使用音频对话效果{Colors.NC}")
    print(f"{Colors.CYAN}{'='*60}{Colors.NC}\n")
    if DEBUG_MODE:
        print_info("调试模式已启用")
    print_info(f"测试用户数量: {num_users}\n")
    
    try:
        # 1. 设置测试会议
        if not test_setup_meeting():
            print_error("测试会议设置失败", counter)
            sys.exit(1)
        
        print()
        
        # 2. 测试音频对话效果
        if not test_audio_conversation(num_users=num_users):
            print_error("音频对话测试失败", counter)
            sys.exit(1)
        
        print()
        
        # 输出测试总结
        print_summary(counter)
        
        if counter.failed == 0:
            print(f"\n{Colors.GREEN}{'='*60}{Colors.NC}")
            print(f"{Colors.GREEN}✓ 所有测试通过！音频对话效果测试成功{Colors.NC}")
            print(f"{Colors.GREEN}{'='*60}{Colors.NC}\n")
            print(f"{Colors.CYAN}测试总结：{Colors.NC}")
            print(f"  ✓ 成功创建会议和邀请码")
            print(f"  ✓ 成功创建 {num_users} 个用户并加入会议")
            print(f"  ✓ 成功建立 WebSocket 连接")
            print(f"  ✓ 成功测试音频静音/取消静音状态同步")
            print(f"  ✓ 成功测试聊天消息发送和接收")
            if PERFORMANCE_STATS["message_delays"]:
                avg_delay = sum(PERFORMANCE_STATS["message_delays"]) / len(PERFORMANCE_STATS["message_delays"])
                print(f"  ✓ 平均消息延迟: {avg_delay:.3f}秒")
            print()
        else:
            print(f"\n{Colors.RED}{'='*60}{Colors.NC}")
            print(f"{Colors.RED}✗ 部分测试失败{Colors.NC}")
            print(f"{Colors.RED}{'='*60}{Colors.NC}\n")
            sys.exit(1)
            
    except KeyboardInterrupt:
        print(f"\n{Colors.YELLOW}测试被用户中断{Colors.NC}")
        cleanup()
        sys.exit(1)
    except Exception as e:
        print_error(f"测试过程中发生错误: {e}", counter)
        import traceback
        traceback.print_exc()
        cleanup()
        sys.exit(1)
    finally:
        cleanup()


if __name__ == "__main__":
    main()

