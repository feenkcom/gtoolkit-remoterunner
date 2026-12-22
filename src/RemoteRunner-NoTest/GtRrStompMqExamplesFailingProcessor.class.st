Class {
	#name : #GtRrStompMqExamplesFailingProcessor,
	#superclass : #GtRrStompMqProcessor,
	#category : #'RemoteRunner-NoTest'
}

{ #category : #private }
GtRrStompMqExamplesFailingProcessor >> connect [
	self error: 'Example connection failure'
]
