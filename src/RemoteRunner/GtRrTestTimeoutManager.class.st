"
A timeout manager with a private timer queue and controllable check submission for examples.
"
Class {
	#name : #GtRrTestTimeoutManager,
	#superclass : #GtRrTimeoutManager,
	#instVars : [
		'timerQueue',
		'submitBlock',
		'checkBlock',
		'checkErrorBlock'
	],
	#category : #'RemoteRunner-Examples'
}

{ #category : #accessing }
GtRrTestTimeoutManager >> checkBlock: aBlock [
	checkBlock := aBlock
]

{ #category : #accessing }
GtRrTestTimeoutManager >> checkErrorBlock: aBlock [
	checkErrorBlock := aBlock
]

{ #category : #accessing }
GtRrTestTimeoutManager >> checkReservation [
	^ checkPending
]

{ #category : #private }
GtRrTestTimeoutManager >> checkTimeouts [
	checkBlock ifNotNil: [ checkBlock value ].
	super checkTimeouts
]

{ #category : #initialization }
GtRrTestTimeoutManager >> initialize [
	super initialize.
	timerQueue := TaskAtQueue new processTime: DateAndTime now
]

{ #category : #private }
GtRrTestTimeoutManager >> reportCheckError: anError [
	checkErrorBlock value: anError
]

{ #category : #accessing }
GtRrTestTimeoutManager >> submitBlock: aBlock [
	submitBlock := aBlock
]

{ #category : #private }
GtRrTestTimeoutManager >> submitCheck: aBlock onError: anErrorBlock [
	submitBlock ifNil: [ ^ super submitCheck: aBlock onError: anErrorBlock ].
	submitBlock value: aBlock
]

{ #category : #accessing }
GtRrTestTimeoutManager >> timerQueue [
	^ timerQueue
]
