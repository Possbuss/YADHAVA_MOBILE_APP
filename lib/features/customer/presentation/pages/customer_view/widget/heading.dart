import 'package:flutter/material.dart';

Widget allCustomers({VoidCallback? onAdd}) {
  return Row(
    children: [
      const Expanded(
        child: Text(
          'All Customers',
          style: TextStyle(
            color: Colors.white,
            fontSize: 24,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      if (onAdd != null)
        Material(
          color: const Color(0xff703BF7),
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: onAdd,
            borderRadius: BorderRadius.circular(12),
            child: const SizedBox(
              width: 44,
              height: 44,
              child: Icon(Icons.add, color: Colors.white),
            ),
          ),
        ),
    ],
  );
}
