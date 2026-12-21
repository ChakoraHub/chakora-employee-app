// lib/widgets/login/pin_input.dart
//
// 6-dot PIN input widget — shows filled/empty circles.
// The actual TextField is invisible; PIN dots are rendered on top.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class PinInput extends StatelessWidget {
  final int pinLength;
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;

  const PinInput({
    super.key,
    this.pinLength = 6,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => focusNode.requestFocus(),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Invisible capture field
          SizedBox(
            height: 0,
            width: 0,
            child: Opacity(
              opacity: 0,
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                autofocus: false,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(pinLength),
                ],
                onChanged: onChanged,
              ),
            ),
          ),
          // PIN dot row
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(pinLength, (index) {
              return AnimatedBuilder(
                animation: controller,
                builder: (context, _) {
                  final isFilled = index < controller.text.length;
                  return Container(
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isFilled
                          ? const Color(0xFF0078D7)
                          : Colors.transparent,
                      border: Border.all(
                        color: isFilled
                            ? const Color(0xFF0078D7)
                            : const Color(0xFFCBD5E1),
                        width: 2,
                      ),
                    ),
                  );
                },
              );
            }),
          ),
        ],
      ),
    );
  }
}
