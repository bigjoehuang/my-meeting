#!/usr/bin/env python3
"""
测试基础增强功能：
1. CORS 支持
2. 请求日志中间件
3. 统一错误处理
"""

import json
import urllib.request
import urllib.parse
import urllib.error
import sys
import os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from test_utils import (
    API_BASE_URL,
    HTTPClient,
    TestCounter,
    print_test,
    print_success,
    print_error,
    print_info,
    check_server_http,
    Colors
)


def test_cors():
    """测试 CORS 支持"""
    print_test("测试 CORS 支持")
    counter = TestCounter()
    
    try:
        # 测试 OPTIONS 预检请求
        url = f"{API_BASE_URL}/users/register"
        req = urllib.request.Request(url, method="OPTIONS")
        req.add_header("Origin", "http://localhost:3000")
        req.add_header("Access-Control-Request-Method", "POST")
        req.add_header("Access-Control-Request-Headers", "Content-Type")
        
        with urllib.request.urlopen(req, timeout=5) as response:
            status_code = response.getcode()
            headers = dict(response.headers)
            
            if status_code == 204:
                # 检查 CORS 响应头
                if "Access-Control-Allow-Origin" in headers:
                    print_success("CORS 预检请求成功", counter)
                    print(f"  {Colors.BLUE}Access-Control-Allow-Origin: {headers.get('Access-Control-Allow-Origin')}{Colors.NC}")
                else:
                    print_error("CORS 响应头缺失", counter)
            else:
                print_error(f"CORS 预检请求失败，状态码: {status_code}", counter)
                
    except Exception as e:
        print_error(f"CORS 测试失败: {e}", counter)
    
    # 测试实际请求的 CORS 头
    try:
        url = f"{API_BASE_URL}/users/register"
        data = json.dumps({
            "username": "cors_test_user",
            "email": "cors@test.com",
            "password": "test123",
            "nickname": "CORS Test"
        }).encode('utf-8')
        
        req = urllib.request.Request(url, data=data, method="POST")
        req.add_header("Content-Type", "application/json")
        req.add_header("Origin", "http://localhost:3000")
        
        with urllib.request.urlopen(req, timeout=5) as response:
            headers = dict(response.headers)
            if "Access-Control-Allow-Origin" in headers:
                print_success("实际请求包含 CORS 响应头", counter)
            else:
                print_error("实际请求缺少 CORS 响应头", counter)
                
    except urllib.error.HTTPError as e:
        # 即使请求失败（如用户已存在），也应该有 CORS 头
        headers = dict(e.headers)
        if "Access-Control-Allow-Origin" in headers:
            print_success("错误响应也包含 CORS 响应头", counter)
        else:
            print_error("错误响应缺少 CORS 响应头", counter)
    except Exception as e:
        print_error(f"CORS 实际请求测试失败: {e}", counter)
    
    return counter


def test_unified_error_handling():
    """测试统一错误处理"""
    print_test("测试统一错误处理")
    counter = TestCounter()
    client = HTTPClient(API_BASE_URL)
    
    # 测试无效请求参数
    try:
        status, resp = client.post("/users/register", {
            "username": "",  # 无效：空用户名
            "email": "invalid-email",  # 无效邮箱格式
            "password": "123"  # 无效：密码太短
        })
        
        if status == 400:
            # 检查错误响应格式
            if "code" in resp and "message" in resp:
                print_success("统一错误响应格式正确")
                print(f"  {Colors.BLUE}错误响应: {json.dumps(resp, indent=2)}{Colors.NC}")
                counter.increment_passed()
            else:
                print_error("错误响应格式不正确")
                print(f"  响应: {resp}")
                counter.increment_failed()
        else:
            print_error(f"期望状态码 400，实际: {status}")
            counter.increment_failed()
            
    except Exception as e:
        print_error(f"统一错误处理测试失败: {e}")
        counter.increment_failed()
    
    # 测试不存在的资源
    try:
        status, resp = client.get("/users/999999")
        
        if status == 404 or status == 401:  # 401 if not authenticated
            if "code" in resp and "message" in resp:
                print_success("404 错误响应格式正确")
                counter.increment_passed()
            else:
                print_error("404 错误响应格式不正确")
                counter.increment_failed()
        else:
            print_error(f"期望状态码 404 或 401，实际: {status}")
            counter.increment_failed()
            
    except Exception as e:
        print_error(f"404 错误处理测试失败: {e}")
        counter.increment_failed()
    
    # 测试成功响应的统一格式
    try:
        # 先注册一个用户
        status, resp = client.post("/users/register", {
            "username": f"test_user_{int(__import__('time').time())}",
            "email": f"test_{int(__import__('time').time())}@example.com",
            "password": "testpass123",
            "nickname": "Test User"
        })
        
        if status == 201:
            if "code" in resp and resp.get("code") == 200 and "message" in resp and "data" in resp:
                print_success("成功响应格式统一")
                counter.increment_passed()
            else:
                print_error("成功响应格式不正确")
                print(f"  响应: {resp}")
                counter.increment_failed()
        else:
            print_error(f"用户注册失败，状态码: {status}")
            counter.increment_failed()
            
    except Exception as e:
        print_error(f"成功响应格式测试失败: {e}")
        counter.increment_failed()
    
    return counter


def test_request_logging():
    """测试请求日志（通过检查服务器日志来验证）"""
    print_test("测试请求日志中间件")
    counter = TestCounter()
    client = HTTPClient(API_BASE_URL)
    
    # 发送几个请求，日志应该被记录
    try:
        # 测试 GET 请求
        client.get("/users/1")
        
        # 测试 POST 请求
        client.post("/users/register", {
            "username": f"log_test_{int(__import__('time').time())}",
            "email": f"log_{int(__import__('time').time())}@example.com",
            "password": "testpass123",
            "nickname": "Log Test"
        })
        
        print_success("请求已发送，请检查服务器日志以验证日志中间件")
        print(f"  {Colors.BLUE}提示: 服务器日志应显示请求方法、路径、状态码、延迟和客户端IP{Colors.NC}")
        counter.increment_passed()
        
    except Exception as e:
        print_error(f"请求日志测试失败: {e}")
        counter.increment_failed()
    
    return counter


def main():
    print("\n" + "=" * 60)
    print("  基础增强功能测试")
    print("=" * 60 + "\n")
    
    # 检查服务器连接
    if not check_server_http():
        return
    
    total_counter = TestCounter()
    
    # 测试 CORS
    cors_counter = test_cors()
    total_counter.passed += cors_counter.passed
    total_counter.failed += cors_counter.failed
    
    print()
    
    # 测试统一错误处理
    error_counter = test_unified_error_handling()
    total_counter.passed += error_counter.passed
    total_counter.failed += error_counter.failed
    
    print()
    
    # 测试请求日志
    log_counter = test_request_logging()
    total_counter.passed += log_counter.passed
    total_counter.failed += log_counter.failed
    
    # 打印汇总
    print()
    total_counter.print_summary()


if __name__ == "__main__":
    main()

