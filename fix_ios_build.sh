#!/bin/bash
# iOS 构建修复脚本

set -e

echo "=== 开始修复 iOS 构建问题 ==="
cd frontend

echo "1. 清理 Flutter 构建缓存..."
flutter clean

echo "2. 清理 iOS 目录..."
cd ios
rm -rf Pods Podfile.lock .symlinks
rm -rf Flutter/Flutter.framework Flutter/Flutter.podspec

echo "3. 重新获取 Flutter 依赖..."
cd ..
flutter pub get

echo "4. 重新安装 CocoaPods 依赖..."
cd ios
pod deintegrate 2>/dev/null || true
pod install --repo-update

echo "5. 验证构建..."
cd ..
flutter build ios --no-codesign

echo ""
echo "=== 修复完成 ==="
echo ""
echo "✅ 重要提示："
echo "   1. 在 Xcode 中打开项目时，请打开 Runner.xcworkspace（不是 Runner.xcodeproj）"
echo "   2. 如果还有问题，请清理 Xcode DerivedData："
echo "      rm -rf ~/Library/Developer/Xcode/DerivedData/*"
echo ""
