#!/usr/bin/env python3
"""
工具脚本：通过 UUID 查询会议的数字 ID

使用方法：
python get_meeting_id.py <uuid>

或者交互式输入：
python get_meeting_id.py
"""

import sys
import json
from test_utils import HTTPClient, TestUser, print_test, print_success, print_error, Colors

# API 基础 URL
BASE_URL = "http://localhost:8080/api/v1"

def get_meeting_by_uuid(uuid: str):
    """通过 UUID 查询会议信息（需要先找到数字 ID）"""
    print(f"\n{Colors.CYAN}{'='*60}{Colors.NC}")
    print(f"{Colors.CYAN}查询会议信息{Colors.NC}")
    print(f"{Colors.CYAN}{'='*60}{Colors.NC}\n")
    
    # 创建一个临时用户用于查询
    print_test("创建临时用户用于查询")
    http_client = HTTPClient(BASE_URL)
    test_user = TestUser(http_client)
    
    import time
    timestamp = int(time.time())
    username = f"temp_user_{timestamp}"
    password = "temp_pass123"
    
    if not test_user.register(username, password, f"Temp User {timestamp}"):
        print_error(f"用户注册失败: {test_user.error}")
        return None
    
    if not test_user.login(username, password):
        print_error(f"用户登录失败: {test_user.error}")
        return None
    
    print_success("临时用户创建成功")
    
    # 注意：当前 API 不支持直接通过 UUID 查询
    # 我们需要通过数据库查询或者修改 API
    # 这里提供一个替代方案：列出所有会议（如果 API 支持）
    # 或者提示用户查看后端日志
    
    print_error("当前 API 不支持通过 UUID 直接查询会议")
    print(f"\n{Colors.YELLOW}替代方案：{Colors.NC}")
    print(f"{Colors.YELLOW}1. 查看后端日志，找到创建会议时的响应，其中包含数字 ID{Colors.NC}")
    print(f"{Colors.YELLOW}2. 或者在 Flutter 应用中，重新打开会议详情（已更新代码显示数字 ID）{Colors.NC}")
    print(f"{Colors.YELLOW}3. 或者查看数据库，通过 UUID 查询数字 ID{Colors.NC}")
    
    return None

def query_database_directly(uuid: str):
    """直接查询数据库（需要数据库连接）"""
    print(f"\n{Colors.CYAN}尝试直接查询数据库...{Colors.NC}")
    print(f"{Colors.YELLOW}注意：这需要数据库连接配置{Colors.NC}")
    
    try:
        import psycopg2
        from backend.config import database
        
        # 这里需要数据库配置
        # 暂时跳过，因为需要配置数据库连接
        print_error("数据库查询功能需要配置数据库连接")
        return None
    except ImportError:
        print_error("需要安装 psycopg2 库才能直接查询数据库")
        return None

def main():
    """主函数"""
    if len(sys.argv) >= 2:
        uuid = sys.argv[1]
    else:
        print(f"{Colors.YELLOW}请输入会议 UUID：{Colors.NC}")
        uuid = input("UUID: ").strip()
        
        if not uuid:
            print_error("UUID 不能为空")
            sys.exit(1)
    
    # 尝试查询
    result = get_meeting_by_uuid(uuid)
    
    if result:
        print(f"\n{Colors.GREEN}{'='*60}{Colors.NC}")
        print(f"{Colors.GREEN}查询成功！{Colors.NC}")
        print(f"{Colors.GREEN}{'='*60}{Colors.NC}\n")
        print(json.dumps(result, indent=2, ensure_ascii=False))
    else:
        print(f"\n{Colors.YELLOW}{'='*60}{Colors.NC}")
        print(f"{Colors.YELLOW}提示：请使用以下方法获取数字 ID{Colors.NC}")
        print(f"{Colors.YELLOW}{'='*60}{Colors.NC}\n")
        print(f"{Colors.CYAN}方法 1：查看后端日志{Colors.NC}")
        print(f"  创建会议时，后端会返回响应，其中包含数字 ID")
        print(f"  格式：{{\"code\": 201, \"data\": {{\"id\": 123, \"meeting_id\": \"{uuid}\", ...}}}}\n")
        print(f"{Colors.CYAN}方法 2：重启 Flutter 应用{Colors.NC}")
        print(f"  代码已更新，会议详情现在会显示数字 ID")
        print(f"  完全关闭应用后重新打开，然后查看会议详情\n")
        print(f"{Colors.CYAN}方法 3：直接查询数据库{Colors.NC}")
        print(f"  SELECT id FROM meetings WHERE meeting_id = '{uuid}';")

if __name__ == "__main__":
    main()

