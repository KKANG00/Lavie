//
//  LavieMark.swift
//  Lavie
//
//  공유 카드 워터마크: 앱 아이콘의 vie 마크(배경을 뺀 이미지, Assets VieMark)만 작게.
//

import SwiftUI

struct LavieWatermark: View {
    var height: CGFloat = 20

    var body: some View {
        Image("VieMark")
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(height: height)
            .accessibilityLabel("라비")
    }
}
