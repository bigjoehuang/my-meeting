#!/usr/bin/env python3
"""
测试脚本：模拟第二个用户加入会议

使用方法：
1. 在 Flutter 应用中创建会议，获取会议ID和邀请码
2. 运行此脚本，传入会议ID和邀请码：
   python test_join_meeting.py <meeting_id> <invite_code>
   
或者交互式输入：
   python test_join_meeting.py
"""

import sys
import time
import json
from test_utils import HTTPClient, TestUser, print_test, print_success, print_error, Colors

# API 基础 URL
BASE_URL = "http://localhost:8080/api/v1"

def test_join_meeting(meeting_id: str, invite_code: str):
    """测试加入会议流程"""
    print(f"\n{Colors.CYAN}{'='*60}{Colors.NC}")
    print(f"{Colors.CYAN}测试：模拟第二个用户加入会议{Colors.NC}")
    print(f"{Colors.CYAN}{'='*60}{Colors.NC}\n")
    
    # 创建第二个测试用户
    print_test("创建第二个测试用户")
    http_client = HTTPClient(BASE_URL)
    test_user = TestUser(http_client)
    
    # 使用时间戳确保用户名唯一
    timestamp = int(time.time())
    username = f"testuser2_{timestamp}"
    password = "testpass123"
    
    if test_user.register(username, password, f"Test User 2 {timestamp}"):
        print_success(f"用户注册成功: {username}")
    else:
        print_error(f"用户注册失败: {test_user.error}")
        return False
    
    if test_user.login(username, password):
        print_success(f"用户登录成功: {username}")
    else:
        print_error(f"用户登录失败: {test_user.error}")
        return False
    
    # 首先，如果 meeting_id 是 UUID，需要通过 UUID 查找数字 ID
    # 尝试直接使用，如果是数字则直接使用，如果是 UUID 则需要先查询
    numeric_meeting_id = None
    try:
        # 尝试解析为数字
        numeric_meeting_id = int(meeting_id)
        print_test(f"使用数字会议 ID: {numeric_meeting_id}")
    except ValueError:
        # 如果不是数字，可能是 UUID，需要通过 API 查询
        print_test(f"检测到 UUID 格式，尝试查找会议数字 ID: {meeting_id}")
        print_error("当前 API 不支持通过 UUID 直接查询会议")
        print(f"{Colors.YELLOW}提示：{Colors.NC}")
        print(f"{Colors.YELLOW}  - 在 Flutter 应用中，会议详情显示的是 UUID (meeting_id){Colors.NC}")
        print(f"{Colors.YELLOW}  - 但 API 需要的是数字 ID (id){Colors.NC}")
        print(f"{Colors.YELLOW}  - 数字 ID 在创建会议时的响应中，或者可以通过后端日志查看{Colors.NC}")
        print(f"{Colors.YELLOW}  - 你也可以在 Flutter 应用的会议详情中查看数字 ID（如果已添加）{Colors.NC}")
        return False
    
    # 加入会议
    print_test(f"加入会议 (ID: {numeric_meeting_id}, 邀请码: {invite_code})")
    status_code, data = http_client.post(
        f"/meetings/{numeric_meeting_id}/join",
        headers=test_user.get_auth_header(),
        data={
            "invite_code": invite_code
        }
    )
    
    if status_code == 200:
        print_success("成功加入会议")
        print(f"\n{Colors.GREEN}会议信息：{Colors.NC}")
        print(json.dumps(data, indent=2, ensure_ascii=False))
        return True
    else:
        print_error(f"加入会议失败: {data.get('message', '未知错误')}")
        print(f"状态码: {status_code}")
        print(f"响应: {json.dumps(data, indent=2, ensure_ascii=False)}")
        return False

def main():
    """主函数"""
    if len(sys.argv) >= 3:
        meeting_id = sys.argv[1]
        invite_code = sys.argv[2]
    else:
        print(f"{Colors.YELLOW}请输入会议信息：{Colors.NC}")
        print(f"{Colors.YELLOW}注意：会议ID 应该是数字 ID（不是 UUID）{Colors.NC}")
        print(f"{Colors.YELLOW}在 Flutter 应用中，会议详情显示的是 UUID，但 API 需要数字 ID{Colors.NC}")
        print(f"{Colors.YELLOW}数字 ID 通常在创建会议时的响应中，或者可以通过 API 查询获取{Colors.NC}\n")
        meeting_id = input("会议ID (数字): ").strip()
        invite_code = input("邀请码: ").strip()
        
        if not meeting_id or not invite_code:
            print_error("会议ID和邀请码不能为空")
            sys.exit(1)
    
    success = test_join_meeting(meeting_id, invite_code)
    
    if success:
        print(f"\n{Colors.GREEN}{'='*60}{Colors.NC}")
        print(f"{Colors.GREEN}✓ 测试完成！第二个用户已成功加入会议{Colors.NC}")
        print(f"{Colors.GREEN}{'='*60}{Colors.NC}\n")
        print(f"{Colors.CYAN}提示：{Colors.NC}")
        print(f"  1. 在 Flutter 应用中，你应该能看到新的参与者")
        print(f"  2. 可以通过 WebSocket 信令服务进行 WebRTC 连接")
        print(f"  3. 可以测试视频通话和聊天功能\n")
    else:
        print(f"\n{Colors.RED}{'='*60}{Colors.NC}")
        print(f"{Colors.RED}✗ 测试失败{Colors.NC}")
        print(f"{Colors.RED}{'='*60}{Colors.NC}\n")
        sys.exit(1)

if __name__ == "__main__":
    main()

