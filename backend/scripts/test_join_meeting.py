#!/usr/bin/env python3
"""
测试脚本：模拟第二个用户加入会议

使用方法：
1. 在 Flutter 应用中创建会议，获取邀请码
2. 运行此脚本，传入邀请码：
   python test_join_meeting.py <invite_code>
   
或者交互式输入：
   python test_join_meeting.py
"""

import sys
import time
import json
from test_utils import HTTPClient, TestUser, print_test, print_success, print_error, Colors

# API 基础 URL
BASE_URL = "http://localhost:8080/api/v1"

def test_join_meeting(invite_code: str):
    """测试加入会议流程（只需要邀请码）"""
    print(f"\n{Colors.CYAN}{'='*60}{Colors.NC}")
    print(f"{Colors.CYAN}测试：模拟第二个用户加入会议{Colors.NC}")
    print(f"{Colors.CYAN}{'='*60}{Colors.NC}\n")
    
    # 创建第二个测试用户
    print_test("创建第二个测试用户")
    http_client = HTTPClient(BASE_URL)
    # 使用 "testuser2" 作为前缀，TestUser 会自动添加时间戳
    test_user = TestUser(http_client, prefix="testuser2")
    
    # 使用 setup() 方法自动注册和登录
    if test_user.setup():
        print_success(f"用户设置成功: {test_user.username}")
    else:
        print_error("用户设置失败（注册或登录失败）")
        return False
    
    # 加入会议（只需要邀请码）
    print_test(f"加入会议 (邀请码: {invite_code})")
    status_code, data = http_client.post(
        "/meetings/join",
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
    if len(sys.argv) >= 2:
        invite_code = sys.argv[1]
    else:
        print(f"{Colors.YELLOW}请输入邀请码：{Colors.NC}")
        invite_code = input("邀请码: ").strip()
        
        if not invite_code:
            print_error("邀请码不能为空")
            sys.exit(1)
    
    success = test_join_meeting(invite_code)
    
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

