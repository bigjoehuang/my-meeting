#!/usr/bin/env python3
"""
测试工具库
提供可重用的测试函数，避免代码重复
"""

import json
import time
import urllib.request
import urllib.parse
import urllib.error
from typing import Optional, Dict, Any, Tuple


class Colors:
    """终端颜色输出"""
    RED = '\033[0;31m'
    GREEN = '\033[0;32m'
    YELLOW = '\033[1;33m'
    BLUE = '\033[0;34m'
    CYAN = '\033[0;36m'
    NC = '\033[0m'  # No Color


class TestCounter:
    """测试计数器"""
    def __init__(self):
        self.passed = 0
        self.failed = 0
    
    def success(self):
        self.passed += 1
    
    def failure(self):
        self.failed += 1
    
    def total(self):
        return self.passed + self.failed
    
    def summary(self):
        return f"{Colors.GREEN}通过: {self.passed}{Colors.NC}\n{Colors.RED}失败: {self.failed}{Colors.NC}\n总计: {self.total()}"


class HTTPClient:
    """HTTP 客户端工具类"""
    def __init__(self, base_url: str):
        self.base_url = base_url.rstrip('/')
    
    def request(self, method: str, path: str, headers: Optional[Dict[str, str]] = None,
                data: Optional[Dict[str, Any]] = None) -> Tuple[int, Dict[str, Any]]:
        """发送 HTTP 请求"""
        url = f"{self.base_url}{path}"
        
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
    
    def get(self, path: str, headers: Optional[Dict[str, str]] = None) -> Tuple[int, Dict[str, Any]]:
        """GET 请求"""
        return self.request("GET", path, headers=headers)
    
    def post(self, path: str, data: Optional[Dict[str, Any]] = None,
             headers: Optional[Dict[str, str]] = None) -> Tuple[int, Dict[str, Any]]:
        """POST 请求"""
        return self.request("POST", path, headers=headers, data=data)
    
    def delete(self, path: str, headers: Optional[Dict[str, str]] = None) -> Tuple[int, Dict[str, Any]]:
        """DELETE 请求"""
        return self.request("DELETE", path, headers=headers)


class TestUser:
    """测试用户管理"""
    def __init__(self, http_client: HTTPClient, prefix: str = "test"):
        self.http_client = http_client
        self.prefix = prefix
        self.username = f"{prefix}_{int(time.time())}"
        self.email = f"{prefix}_{int(time.time())}@example.com"
        self.password = "testpass123"
        self.nickname = f"Test User {prefix}"
        self.token = None
        self.user_id = None
    
    def register(self) -> bool:
        """注册用户"""
        status_code, data = self.http_client.post(
            "/users/register",
            data={
                "username": self.username,
                "email": self.email,
                "password": self.password,
                "nickname": self.nickname
            }
        )
        if status_code not in [200, 201]:
            print_error(f"注册失败 (HTTP {status_code}): {data}")
        return status_code in [200, 201]
    
    def login(self) -> bool:
        """登录并获取 token"""
        status_code, data = self.http_client.post(
            "/users/login",
            data={
                "username": self.username,
                "password": self.password
            }
        )
        
        if status_code == 200 and "data" in data and "token" in data["data"]:
            self.token = data["data"]["token"]
            self.user_id = data["data"].get("user_id")
            return True
        else:
            print_error(f"登录失败 (HTTP {status_code}): {data}")
        return False
    
    def setup(self) -> bool:
        """设置用户（注册 + 登录）"""
        if not self.register():
            print_error(f"用户注册失败 (Username: {self.username})")
            return False
        if not self.login():
            print_error(f"用户登录失败 (Username: {self.username})")
            return False
        return True
    
    def get_auth_header(self) -> Dict[str, str]:
        """获取认证头"""
        if not self.token:
            return {}
        return {"Authorization": f"Bearer {self.token}"}


class TestMeeting:
    """测试会议管理"""
    def __init__(self, http_client: HTTPClient, test_user: TestUser):
        self.http_client = http_client
        self.test_user = test_user
        self.meeting_id = None
    
    def create(self, title: Optional[str] = None, description: Optional[str] = None,
               max_participants: int = 10) -> bool:
        """创建会议"""
        if not title:
            title = f"Test Meeting {int(time.time())}"
        if not description:
            description = "Test meeting for testing"
        
        status_code, data = self.http_client.post(
            "/meetings",
            headers=self.test_user.get_auth_header(),
            data={
                "title": title,
                "description": description,
                "max_participants": max_participants
            }
        )
        
        if status_code in [200, 201] and "data" in data and "id" in data["data"]:
            self.meeting_id = str(data["data"]["id"])
            return True
        return False


def print_test(msg: str):
    """打印测试信息"""
    print(f"{Colors.YELLOW}Testing: {msg}{Colors.NC}")


def print_success(msg: str, counter: Optional[TestCounter] = None):
    """打印成功信息"""
    print(f"{Colors.GREEN}✓ {msg}{Colors.NC}")
    if counter:
        counter.success()


def print_error(msg: str, counter: Optional[TestCounter] = None):
    """打印错误信息"""
    print(f"{Colors.RED}✗ {msg}{Colors.NC}")
    if counter:
        counter.failure()


def print_info(msg: str):
    """打印信息"""
    print(f"{Colors.BLUE}ℹ {msg}{Colors.NC}")


def print_summary(counter: TestCounter):
    """打印测试总结"""
    print()
    print("=" * 60)
    print("  测试结果汇总")
    print("=" * 60)
    print(counter.summary())
    print()
    
    if counter.failed == 0:
        print(f"{Colors.GREEN}所有测试通过！{Colors.NC}")
        return True
    else:
        print(f"{Colors.RED}部分测试失败！{Colors.NC}")
        return False

